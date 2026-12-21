#!/usr/bin/env python3
"""Build a markdown report describing what a flake.lock bump changes.

Compares two checkouts of this flake (OLD = base branch, NEW = bumped branch):

  1. Input table: old -> new rev per changed lock node, compare link, commit count.
  2. Per host: does it still evaluate, and which evaluation warnings are new.
  3. Per host: NixOS / home-manager option set diff (removed, retyped, added).
  4. Per host: closure diff of the evaluated derivations (nothing is built).

Hosts that produce identical output are grouped together so the report stays
readable. Needs: nix, git, python3, and `gh` (with GH_TOKEN) for commit counts.

  flake-update-report.py --old DIR --new DIR [--out report.md] [--hosts A,B]
"""

import argparse
import json
import os
import re
import subprocess
import sys
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
OPTIONS_NIX = HERE / "host-options.nix"
NIX_ENV = {**os.environ, "NO_COLOR": "1"}

# Cap per <details> block so the PR comment stays under GitHub's 64 KiB limit.
MAX_LINES = 150
COMMENT_BUDGET = 60_000


def run(cmd, **kw):
    return subprocess.run(
        cmd, capture_output=True, text=True, env=NIX_ENV, **kw
    )


def log(msg):
    print(msg, file=sys.stderr, flush=True)


# --------------------------------------------------------------------------
# 1. Lock file diff
# --------------------------------------------------------------------------


def load_lock(d):
    return json.loads((Path(d) / "flake.lock").read_text())


def root_labels(lock):
    """node name -> label used in flake.nix (direct inputs only)."""
    root = lock["nodes"][lock["root"]]
    return {v: k for k, v in root.get("inputs", {}).items() if isinstance(v, str)}


def source_url(locked):
    t = locked.get("type")
    if t == "github":
        return f"https://github.com/{locked['owner']}/{locked['repo']}"
    if t == "gitlab":
        return f"https://{locked.get('host', 'gitlab.com')}/{locked['owner']}/{locked['repo']}"
    if t == "git":
        return locked.get("url")
    return None


def gh_compare(locked_old, locked_new):
    """(commit count or None, status or None, compare url or None)."""
    base = source_url(locked_new)
    a, b = locked_old.get("rev"), locked_new.get("rev")
    if not (base and a and b):
        return None, None, None
    if locked_new.get("type") != "github":
        return None, None, None
    url = f"{base}/compare/{a}...{b}"
    r = run(
        [
            "gh", "api", f"repos/{locked_new['owner']}/{locked_new['repo']}/compare/{a}...{b}?per_page=1",
            "--jq", '[.total_commits, .status] | @tsv',
        ]
    )
    if r.returncode != 0:
        return None, None, url
    count, status = r.stdout.strip().split("\t")
    return int(count), status, url


def fmt_rev(locked):
    rev = locked.get("rev")
    return f"`{rev[:7]}`" if rev else "`?`"


def lock_section(old_dir, new_dir):
    old, new = load_lock(old_dir), load_lock(new_dir)
    labels = root_labels(new) | {k: v for k, v in root_labels(old).items()}
    changed = []  # (label, direct, old_locked, new_locked)
    for name in sorted(set(old["nodes"]) | set(new["nodes"])):
        if name == old["root"] or name == new["root"]:
            continue
        o = old["nodes"].get(name, {}).get("locked")
        n = new["nodes"].get(name, {}).get("locked")
        if o == n:
            continue
        changed.append((labels.get(name, name), name in labels, o, n))

    def row(label, o, n):
        if o and n:
            count, status, link = gh_compare(o, n)
            rng = f"{fmt_rev(o)} → {fmt_rev(n)}"
            if link:
                rng = f"[{rng}]({link})"
            days = ""
            if o.get("lastModified") and n.get("lastModified"):
                d = (n["lastModified"] - o["lastModified"]) / 86400
                days = f"{d:+.1f} d"
            if count is None:
                commits = "?" if link else "–"
            else:
                commits = str(count)
                if status in ("diverged", "behind"):
                    commits += f" ({status})"
            return f"| `{label}` | {rng} | {commits} | {days} |"
        if n:
            return f"| `{label}` | added ({fmt_rev(n)}) | | |"
        return f"| `{label}` | removed ({fmt_rev(o)}) | | |"

    head = "| input | revs (compare) | commits | Δ date |\n|---|---|---|---|"
    direct = [row(l, o, n) for l, d, o, n in changed if d]
    trans = [row(l, o, n) for l, d, o, n in changed if not d]
    out = ["## Input changes", ""]
    out += [head, *direct] if direct else ["_No direct inputs changed._"]
    if trans:
        out += [
            "",
            f"<details><summary>{len(trans)} transitive input(s) also changed</summary>",
            "",
            head,
            *trans,
            "",
            "</details>",
        ]
    return "\n".join(out)


# --------------------------------------------------------------------------
# 2-4. Per-host evaluation
# --------------------------------------------------------------------------


def host_names(new_dir):
    r = run(
        ["nix", "eval", "--json", f"{new_dir}#nixosConfigurations", "--apply", "builtins.attrNames"]
    )
    if r.returncode != 0:
        sys.exit(f"cannot list hosts:\n{r.stderr}")
    return json.loads(r.stdout)


WARN_START = re.compile(r"^(evaluation warning|warning|trace): ")


def parse_warnings(stderr):
    """Group stderr into warning records (multi-line messages stay together)."""
    out, cur = [], None
    for line in stderr.splitlines():
        if WARN_START.match(line):
            cur = [line.split(": ", 1)[1]]
            out.append(cur)
        elif cur is not None and line.startswith((" ", "\t")):
            cur.append(line.strip())
        else:
            cur = None
    return {" ".join(w).strip() for w in out if "dirty" not in w[0]}


def eval_host(d, host):
    """Evaluate one host; returns dict(drv, error, warnings, options)."""
    res = {"drv": None, "error": None, "warnings": set(), "options": {}}
    r = run(
        [
            "nix", "eval", "--no-eval-cache", "--raw",
            f"{d}#nixosConfigurations.{host}.config.system.build.toplevel.drvPath",
        ]
    )
    res["warnings"] = parse_warnings(r.stderr)
    if r.returncode == 0:
        res["drv"] = r.stdout.strip()
    else:
        lines = [l for l in r.stderr.splitlines() if l.strip()]
        res["error"] = "\n".join(lines[-25:])
    expr = f'import {OPTIONS_NIX} {{ flake = "{d}"; host = "{host}"; }}'
    o = run(["nix", "eval", "--impure", "--json", "--expr", expr])
    if o.returncode == 0:
        res["options"] = json.loads(o.stdout)
    else:
        res["options_error"] = "\n".join(o.stderr.splitlines()[-10:])
    return res


NOISE_TOKEN = re.compile(
    r"(\.(patch|diff|tar(\.\w+)?|tgz|zip|gem|crate|whl|jar|deb|rpm)$"
    r"|-go-modules|-vendor|-source|-src$|^ε$|^∅$|^[+-]?[\d.]+ [KMGT]iB$)"
)
NOISE_NAME = re.compile(
    r"(\.(patch|diff|tar(\.\w+)?|tgz|zip|gem|crate|whl|jar|deb|rpm)$"
    r"|-src$|-source|-go-modules|-vendor|\?|^[0-9a-f]{20,}|^[\d.]+$)"
)


def clean_closure_line(line):
    """Reduce a `nix store diff-closures` line on .drv files to version changes."""
    m = re.match(r"^(\S.*?): (.*?) → (.*)$", line)
    if not m:
        return None
    name, a, b = m.groups()
    name = re.sub(r"\.drv$", "", name)
    if NOISE_NAME.search(name):
        return None

    def toks(s):
        out = []
        for t in s.split(", "):
            t = re.sub(r"\.drv$", "", t.strip())
            if t and not NOISE_TOKEN.search(t):
                out.append(t)
        return out

    ta, tb = toks(a), toks(b)
    if ta == tb:
        return None
    return f"{name}: {', '.join(ta) or '∅'} → {', '.join(tb) or '∅'}"


def closure_diff(old_drv, new_drv):
    r = run(["nix", "store", "diff-closures", old_drv, new_drv])
    if r.returncode != 0:
        return None
    lines = (clean_closure_line(l) for l in r.stdout.splitlines())
    return sorted({l for l in lines if l})


def option_diff(old, new):
    removed = sorted(set(old) - set(new))
    added = sorted(set(new) - set(old))
    retyped = sorted(k for k in set(old) & set(new) if old[k] != new[k])
    out = [f"- removed `{k}`" for k in removed]
    out += [f"- type changed `{k}`: {old[k]} → {new[k]}" for k in retyped]
    added_l = [f"- added `{k}`" for k in added]
    return out, added_l


def group_hosts(per_host):
    """{host: [lines]} -> [(hosts, [lines])], lines common to most hosts first."""
    by_line = defaultdict(set)
    for host, lines in per_host.items():
        for l in lines:
            by_line[l].add(host)
    by_set = defaultdict(list)
    for l, hosts in by_line.items():
        by_set[frozenset(hosts)].append(l)
    groups = [(sorted(h), sorted(ls)) for h, ls in by_set.items()]
    groups.sort(key=lambda g: (-len(g[0]), g[0]))
    return groups


def render_groups(per_host, all_hosts, empty="_None._"):
    groups = group_hosts(per_host)
    if not groups:
        return empty
    out = []
    for hosts, lines in groups:
        title = (
            f"All {len(hosts)} evaluated hosts"
            if len(hosts) == len(all_hosts) and len(hosts) > 1
            else ", ".join(f"`{h}`" for h in hosts)
        )
        out += [f"**{title}**", ""]
        out += lines[:MAX_LINES]
        if len(lines) > MAX_LINES:
            out.append(f"- … {len(lines) - MAX_LINES} more (see the workflow artifact)")
        out.append("")
    return "\n".join(out).rstrip()


def details(summary, body):
    return f"<details><summary>{summary}</summary>\n\n{body}\n\n</details>"


def hosts_section(old_dir, new_dir, hosts):
    results = {}
    for h in hosts:
        log(f"== {h}: evaluating base")
        o = eval_host(old_dir, h)
        log(f"== {h}: evaluating bump")
        n = eval_host(new_dir, h)
        results[h] = (o, n)

    broke, still_broken, ok = [], [], []
    for h, (o, n) in results.items():
        if n["error"] and not o["error"]:
            broke.append(h)
        elif n["error"]:
            still_broken.append(h)
        else:
            ok.append(h)

    out = []

    # ---- summary table -----------------------------------------------------
    out += ["## Hosts", "", "| host | eval | new warnings | options removed / retyped / added | closure changes |", "|---|---|---|---|---|"]
    new_warn, opt_main, opt_added, closure = {}, {}, {}, {}
    for h, (o, n) in results.items():
        if n["error"]:
            status = "❌ breaks" if not o["error"] else "❌ already failing"
        else:
            status = "✅"
        nw = sorted(n["warnings"] - o["warnings"])
        new_warn[h] = [f"- {w}" for w in nw]
        main, added = option_diff(o["options"], n["options"]) if o["options"] and n["options"] else ([], [])
        opt_main[h], opt_added[h] = main, added
        nrem = sum(1 for l in main if l.startswith("- removed"))
        nret = len(main) - nrem
        if o["drv"] and n["drv"]:
            cd = closure_diff(o["drv"], n["drv"])
            closure[h] = [f"- {l}" for l in cd] if cd is not None else []
            ncl = str(len(cd)) if cd is not None else "?"
        else:
            ncl = "–"
        out.append(f"| `{h}` | {status} | {len(nw)} | {nrem} / {nret} / {len(added)} | {ncl} |")
    out.append("")

    # ---- breakage ----------------------------------------------------------
    if broke:
        out += ["### ❌ Hosts that stop evaluating on the bump", ""]
        for h in broke:
            out.append(details(f"<code>{h}</code>", "```\n" + results[h][1]["error"] + "\n```"))
            out.append("")
    if still_broken:
        out += ["### ⚠️ Hosts that already fail on the base branch", ""]
        for h in still_broken:
            out.append(details(f"<code>{h}</code>", "```\n" + results[h][1]["error"] + "\n```"))
            out.append("")

    # ---- warnings ----------------------------------------------------------
    out += ["### New evaluation warnings", "", "Warnings present after the bump that were not there before (deprecations, renamed options).", ""]
    out += [render_groups(new_warn, hosts, "_No new warnings._"), ""]

    # ---- options -----------------------------------------------------------
    out += ["### Option changes", ""]
    out += ["Removed or retyped options are what usually breaks a config; hosts that set one fail to evaluate above.", ""]
    out += [render_groups(opt_main, hosts, "_No options removed or retyped._"), ""]
    if any(opt_added.values()):
        out += [details("Added options", render_groups(opt_added, hosts)), ""]
    for h, (o, n) in results.items():
        if "options_error" in n:
            out.append(f"_Option dump failed for `{h}`: {n['options_error'].splitlines()[-1]}_")

    # ---- closures ----------------------------------------------------------
    out += ["", "### Closure changes", ""]
    out += [
        "Version changes between the two evaluated derivation closures (nothing is built; "
        "patches, source tarballs and sizes are filtered out). Build-time tools such as "
        "compilers appear here too, so this overstates the *runtime* change.",
        "",
    ]
    out += [details("Per-host version changes", render_groups(closure, hosts, "_No version changes._")), ""]
    return "\n".join(out)


# --------------------------------------------------------------------------


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--old", required=True, help="checkout of the base branch")
    ap.add_argument("--new", required=True, help="checkout of the bumped branch")
    ap.add_argument("--out", default="flake-update-report.md")
    ap.add_argument("--hosts", help="comma-separated subset of nixosConfigurations")
    args = ap.parse_args()

    old, new = str(Path(args.old).resolve()), str(Path(args.new).resolve())
    hosts = args.hosts.split(",") if args.hosts else host_names(new)

    parts = [
        "# Flake update report",
        f"_Generated {datetime.now(timezone.utc):%Y-%m-%d %H:%M} UTC. "
        "Base = target branch, bump = this PR. Evaluation only, no builds._",
        "",
        lock_section(old, new),
        "",
        hosts_section(old, new, hosts),
    ]
    report = "\n".join(parts) + "\n"
    Path(args.out).write_text(report)

    # PR-comment variant: trimmed to fit GitHub's comment size limit.
    comment = report
    if len(comment) > COMMENT_BUDGET:
        comment = (
            comment[:COMMENT_BUDGET].rsplit("\n", 1)[0]
            + "\n\n_Report truncated, see the full version in the workflow artifact._\n"
        )
    Path(args.out).with_suffix(".comment.md").write_text(comment)


if __name__ == "__main__":
    main()
