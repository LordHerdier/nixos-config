# home/modules/cmus.nix
#
# cmus (nixpkgs) with Colemak n/e/u/i = left/down/up/right, matching
# nvim/tmux/spotify-player/wiremix. Writes ~/.config/cmus/rc.
#
# cmus binds are layered: a context (library, browser, ...) overrides
# `common`. The browser has its own `i` and `u`, so those are rebound
# there too or they would shadow the movement keys.
#
# Displaced defaults:
#   n/N  search-next/prev -> k/K (the colemak-vim swap)
#   i    win-sel-cur      -> j
#   e/E  add to queue     -> w/W
#   i    browser hidden   -> h   (browser only)
#   h/l  seek             -> n/i (+ N/I for a minute)
#   u    update-cache     -> `:update-cache` (U still does win-update-cache)

{ ... }:

{
  programs.cmus = {
    enable = true;

    extraConfig = ''
      # ── Free the keys we are about to reuse ─────────────────────────
      unbind -f common h
      unbind -f common l
      unbind -f common E
      unbind -f common N
      unbind -f browser u
      unbind -f browser i

      # ── Movement: n/e/u/i = left/down/up/right ──────────────────────
      bind -f common u win-up
      bind -f common e win-down
      bind -f common n seek -5
      bind -f common i seek +5
      bind -f common N seek -1m
      bind -f common I seek +1m
      bind -f browser u win-up
      bind -f browser e win-down

      # ── Where the displaced defaults went ───────────────────────────
      bind -f common k search-next
      bind -f common K search-prev
      bind -f common j win-sel-cur
      bind -f common w win-add-q
      bind -f common W win-add-Q
      bind -f browser h toggle show_hidden
    '';
  };
}
