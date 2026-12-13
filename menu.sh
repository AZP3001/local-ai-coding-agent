# Arrow-key menu like Claude Code. Usage: i=$(menu "Title" default_index item...)
# Up/Down (or k/j) move, Enter picks, Esc cancels (returns 1). Draws on stderr so $(...) works.
# An item starting with # is shown greyed out (without the #) and can't be picked: the cursor skips it.
menu() {
    local title="$1" sel="$2" key i; shift 2
    local items=("$@") n=$# width=$(( $(tput cols 2>/dev/null || echo 80) - 4 ))
    printf '%s\n' "$title" >&2
    while true; do
        for i in "${!items[@]}"; do
            if [[ ${items[$i]} == '#'* ]]; then printf '\e[2K\e[90m   %s\e[0m\n' "${items[$i]:1:width}" >&2
            elif (( i == sel )); then printf '\e[2K\e[36m ❯ %s\e[0m\n' "${items[$i]:0:width}" >&2
            else printf '\e[2K   %s\n' "${items[$i]:0:width}" >&2; fi
        done
        IFS= read -rsn1 key </dev/tty
        [[ $key == $'\e' ]] && { read -rsn2 -t 0.05 key </dev/tty; key="ESC$key"; }
        case "$key" in
            'ESC[A'|k) for _ in "${items[@]}"; do (( sel = (sel - 1 + n) % n )); [[ ${items[$sel]} == '#'* ]] || break; done ;;
            'ESC[B'|j) for _ in "${items[@]}"; do (( sel = (sel + 1) % n )); [[ ${items[$sel]} == '#'* ]] || break; done ;;
            '') echo "$sel"; return 0 ;;
            ESC) return 1 ;;
        esac
        printf '\e[%dA' "$n" >&2  # jump back up and redraw in place
    done
}
