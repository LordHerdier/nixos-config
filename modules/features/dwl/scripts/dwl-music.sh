# dwl-music [ACTION]
#
# Music controller over MPRIS (spotify_player, Spotify, mpv, browsers...),
# through playerctl. With no argument it opens an fzf view of what's playing
# in a centred kitty popup (Super+Shift+M, see dwl-modal); inside it:
#
#   space play/pause   n/p next/previous   h/l seek -/+5s   -/+ volume
#   s shuffle   r repeat (off, all, track)   tab switch player   q quit
#
# The view redraws after each key, not on a timer; ctrl-r redraws it by hand.
# ACTION runs one of those without the popup, for binds and scripts: toggle,
# next, prev, stop, shuffle, repeat, up, down, plus a plain "info" print.
#
# The player is the one picked with tab (kept in $XDG_RUNTIME_DIR), else the
# first that's playing, else the first there is.

pick_file=${XDG_RUNTIME_DIR:-/tmp}/dwl-music-player

# Sets $player to the player to talk to; empty when there are none.
choose_player() {
  local all chosen
  all=$(playerctl -l 2>/dev/null || true)
  player=
  [ -n "$all" ] || return 0
  chosen=$(cat "$pick_file" 2>/dev/null || true)
  if [ -n "$chosen" ] && grep -qxF -- "$chosen" <<<"$all"; then
    player=$chosen
    return 0
  fi
  local p
  while IFS= read -r p; do
    if [ "$(playerctl -p "$p" status 2>/dev/null || true)" = Playing ]; then
      player=$p
      return 0
    fi
  done <<<"$all"
  player=${all%%$'\n'*}
}

# playerctl against the chosen player.
pc() {
  playerctl -p "$player" "$@"
}

# "mm:ss" for a whole number of seconds.
clock() {
  printf '%d:%02d' $(($1 / 60)) $(($1 % 60))
}

# A 30-cell bar for $1 of $2 seconds.
bar() {
  local done=0 i out=
  [ "$2" -gt 0 ] && done=$(($1 * 30 / $2))
  [ "$done" -gt 30 ] && done=30
  for ((i = 0; i < 30; i++)); do
    if [ "$i" -lt "$done" ]; then out+='━'; else out+='─'; fi
  done
  printf '%s' "$out"
}

print_info() {
  choose_player
  if [ -z "$player" ]; then
    echo "  Nothing is playing"
    echo "  (no MPRIS player is running)"
    return 0
  fi

  local status title artist album pos len vol shuffle loop
  status=$(pc status 2>/dev/null || echo Stopped)
  title=$(pc metadata xesam:title 2>/dev/null || true)
  artist=$(pc metadata xesam:artist 2>/dev/null || true)
  album=$(pc metadata xesam:album 2>/dev/null || true)
  pos=$(pc position 2>/dev/null || echo 0)
  len=$(pc metadata mpris:length 2>/dev/null || echo 0)
  vol=$(pc volume 2>/dev/null || echo 0)
  shuffle=$(pc shuffle 2>/dev/null || echo Off)
  loop=$(pc loop 2>/dev/null || echo None)

  # position is in seconds (fractional), length in microseconds.
  pos=${pos%%.*}
  len=$((${len:-0} / 1000000))

  case $status in
    Playing) icon='▶' ;;
    Paused) icon='⏸' ;;
    *) icon='⏹' ;;
  esac
  case $loop in
    Playlist) loop=all ;;
    Track) loop=track ;;
    *) loop=off ;;
  esac

  printf '  %s  %s\n' "$icon" "${title:-(nothing loaded)}"
  [ -n "$artist" ] && printf '     %s\n' "$artist"
  [ -n "$album" ] && printf '     %s\n' "$album"
  echo
  if [ "$len" -gt 0 ]; then
    printf '  %s  %s  %s\n' "$(clock "${pos:-0}")" "$(bar "${pos:-0}" "$len")" "$(clock "$len")"
  fi
  printf '  volume %d%%   shuffle %s   repeat %s\n' \
    "$(awk -v v="$vol" 'BEGIN { printf "%d", v * 100 + 0.5 }')" "${shuffle,,}" "$loop"
  printf '  player %s\n' "$player"
}

# Moves the choice to the next player, wrapping round.
next_player() {
  local all i
  mapfile -t all < <(playerctl -l 2>/dev/null || true)
  [ ${#all[@]} -gt 1 ] || return 0
  choose_player
  for i in "${!all[@]}"; do
    if [ "${all[$i]}" = "$player" ]; then
      printf '%s\n' "${all[$(((i + 1) % ${#all[@]}))]}" >"$pick_file"
      return 0
    fi
  done
  printf '%s\n' "${all[0]}" >"$pick_file"
}

act() {
  choose_player
  if [ -z "$player" ]; then
    notify-send -a Music "No music player is running"
    return 1
  fi
  case $1 in
    toggle) pc play-pause ;;
    next) pc next ;;
    prev) pc previous ;;
    stop) pc stop ;;
    shuffle) pc shuffle toggle ;;
    repeat)
      case $(pc loop 2>/dev/null) in
        None) pc loop Playlist ;;
        Playlist) pc loop Track ;;
        *) pc loop None ;;
      esac
      ;;
    up) pc volume 0.05+ ;;
    down) pc volume 0.05- ;;
    back) pc position 5- ;;
    fwd) pc position 5+ ;;
    *)
      echo "dwl-music: unknown action '$1'" >&2
      return 2
      ;;
  esac
}

case ${1:-} in
  "") ;;
  info)
    print_info
    exit 0
    ;;
  # Internal: fzf's binds call back in with a key's action.
  --do)
    if [ "$2" = player ]; then next_player; else act "$2" || true; fi
    exit 0
    ;;
  *)
    act "$1"
    exit $?
    ;;
esac

# A key runs its action, then redraws. Unbound keys do nothing: --no-input
# leaves the query out of it, so letters are free to bind.
do_redraw() {
  printf 'execute-silent(%s --do %s)+reload(sleep 0.15; %s info)' "$0" "$1" "$0"
}

# fzf's own "q"/esc/ctrl-c close the popup. Reloading is slightly delayed so
# players that apply a change asynchronously (spotify_player) have caught up.
fzf --no-input --no-sort --layout reverse --no-info --no-separator \
  --prompt '' --pointer ' ' --marker ' ' \
  --header $'space play · n/p track · h/l seek · -/+ volume\ns shuffle · r repeat · tab player · q quit' \
  --header-first \
  --bind "start:reload($0 info)" \
  --bind "space:$(do_redraw toggle)" \
  --bind "n:$(do_redraw next)" \
  --bind "p:$(do_redraw prev)" \
  --bind "h:$(do_redraw back)" \
  --bind "l:$(do_redraw fwd)" \
  --bind "-:$(do_redraw down)" \
  --bind "+:$(do_redraw up)" \
  --bind "=:$(do_redraw up)" \
  --bind "s:$(do_redraw shuffle)" \
  --bind "r:$(do_redraw repeat)" \
  --bind "tab:$(do_redraw player)" \
  --bind "ctrl-r:reload($0 info)" \
  --bind "q:abort" </dev/null >/dev/null || true
