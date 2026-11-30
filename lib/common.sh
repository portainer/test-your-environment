# shellcheck shell=sh
# Shared output helpers for test-your-environment.
#
# Sourced by every check script. POSIX sh only - no bashisms.
#
# Color is enabled only when stdout is a terminal and NO_COLOR is unset.
# A parent script can force the decision for its children by exporting
# CHECK_COLOR=1 (on) or CHECK_COLOR=0 (off).

if [ -z "${CHECK_COLOR:-}" ]; then
    if [ -n "${NO_COLOR:-}" ] || [ "${TERM:-}" = "dumb" ] || [ ! -t 1 ]; then
        CHECK_COLOR=0
    else
        CHECK_COLOR=1
    fi
fi

if [ "$CHECK_COLOR" = "1" ]; then
    C_RED=$(printf '\033[31m')
    C_GREEN=$(printf '\033[32m')
    C_YELLOW=$(printf '\033[33m')
    C_BOLD=$(printf '\033[1m')
    C_RESET=$(printf '\033[0m')
else
    C_RED=''
    C_GREEN=''
    C_YELLOW=''
    C_BOLD=''
    C_RESET=''
fi

# result STATUS LABEL MESSAGE
#
# Prints one aligned result line, e.g.
#   [EXPOSED]   --privileged:        accepted - engine executes without restriction
#
# Red    = the dangerous request was accepted / the control is missing
# Green  = the request was refused / the control is active
# Yellow = partial protection, or the check could not reach a verdict
result() {
    _r_status=$1
    _r_label=$2
    _r_msg=$3
    case "$_r_status" in
        EXPOSED|UNENFORCED|INACTIVE) _r_col=$C_RED ;;
        REFUSED|ACTIVE|ENFORCED)     _r_col=$C_GREEN ;;
        *)                           _r_col=$C_YELLOW ;;
    esac
    _r_tag="[$_r_status]"
    # Pad the tag to 13 columns and the label to 21 columns so lines align.
    printf '%s%-13s%s%-21s%s\n' "$_r_col" "$_r_tag" "$C_RESET" "$_r_label:" "$_r_msg"
}

# heading TEXT - prints TEXT underlined with '=' of the same length.
heading() {
    printf '%s%s%s\n' "$C_BOLD" "$1" "$C_RESET"
    printf '%s\n' "$1" | sed 's/./=/g'
}

# info TEXT - progress/diagnostic text on stderr, so it never mixes into
# the result lines on stdout.
info() {
    printf '%s\n' "$*" >&2
}

# first_line TEXT - first non-empty line of TEXT, trimmed to 120 chars.
first_line() {
    printf '%s\n' "$1" | sed -n '/[^[:space:]]/{p;q;}' | cut -c1-120
}

# summarize OUTPUT - print a one-line tally of result tags found in OUTPUT.
summarize() {
    _s_red=$(printf '%s\n' "$1" | grep -cE '\[(EXPOSED|UNENFORCED|INACTIVE)\]')
    _s_green=$(printf '%s\n' "$1" | grep -cE '\[(REFUSED|ACTIVE|ENFORCED)\]')
    _s_total=$(printf '%s\n' "$1" | grep -cE '^.{0,12}\[[A-Z]+\]')
    _s_yellow=$((_s_total - _s_red - _s_green))
    printf '\nSummary: %s%s exposed%s, %s%s partial/attention%s, %s%s refused/contained%s\n' \
        "$C_RED" "$_s_red" "$C_RESET" \
        "$C_YELLOW" "$_s_yellow" "$C_RESET" \
        "$C_GREEN" "$_s_green" "$C_RESET"
}
