# --------------------------------------
# PS1-SAFE COLORS (for prompt only)
# --------------------------------------
RED="\[\e[31m\]"; GRE="\[\e[32m\]"; YEL="\[\e[33m\]"; BOLD="\[\e[1m\]"
BLU="\[\e[34m\]"; MAG="\[\e[35m\]"; CYN="\[\e[36m\]"; ORA="\[\e[38;5;208m\]"
LGRY="\[\e[37m\]"; DGRY="\[\e[90m\]"; WHTE="\[\e[97m\]"; RESET="\[\e[0m\]"

# --------------------------------------
# RAW COLORS (for echo / functions)
# --------------------------------------
R_RED="\e[31m"; R_GRE="\e[32m"; R_YEL="\e[33m"
R_ORA="\e[38;5;208m"; R_WHT="\e[97m"; R_RST="\e[0m"

# --------------------------------------
# LS Colors
# --------------------------------------
LS_COLORS='no=00;37:fi=00:di=00;33:ln=04;36:pi=40;33:so=01;35:bd=40;33;01:'
export LS_COLORS
export CLICOLOR=1

case $- in
    *i*) ;;
      *) return;;
esac

HISTCONTROL=ignoreboth
shopt -s histappend
HISTSIZE=1000
HISTFILESIZE=2000
shopt -s checkwinsize
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/sh lesspipe)"

case "$TERM" in
xterm*|rxvt*)
    TITLE="\[\e]0;\u@\h: \w\a\]"
    ;;
*)
    TITLE=""
    ;;
esac

if [ -x /usr/bin/dircolors ]; then
    test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
    alias ls='ls --color=auto'
    alias grep='grep --color=auto'
    alias fgrep='fgrep --color=auto'
    alias egrep='egrep --color=auto'
fi

alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'

# --------------------------------------
# GIT functions
# --------------------------------------
parse_git_branch() {
  local branch
  branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

  case "$branch" in
    main|master)   printf "${R_GRE}%s${R_RST}" "$branch" ;;
    dev|develop)   printf "${R_YEL}%s${R_RST}" "$branch" ;;
    "")            return ;;
    *)             printf "${R_WHT}%s${R_RST}" "$branch" ;;
  esac
}

parse_venv() {
  [[ -n "$VIRTUAL_ENV" ]] && printf " (%s)" "$(basename "$VIRTUAL_ENV")"
}

# --------------------------------------
# PROMPT CHAR (root vs user)
# --------------------------------------
if [[ $EUID -eq 0 ]]; then
  PROMPT_CHAR="\n   ${BOLD}${WHTE}# ${RESET}"
else
  PROMPT_CHAR="\n   ${ORA}\W${RESET} \
\$(b=\$(parse_git_branch); [[ -n \"\$b\" ]] && printf \"${WHTE}(${RESET}\$b${WHTE})${RESET}\")\
${DGRY}\$(parse_venv) ${BOLD}${WHTE}> ${RESET}"
fi

# --------------------------------------
# OS / Platform
# --------------------------------------
OS_NAME=$(grep "^PRETTY" /etc/os-release | cut -d= -f2 | tr -d \")
PLATFORM="${OS_NAME}${BOLD}${WHTE}-${RESET}${MAG}$(uname -m)${RESET}"

# --------------------------------------
# FINAL PS1 — FIXED (ONLY THIS LINE!)
# --------------------------------------
PS1=$'\n\n'"${BOLD}${WHTE}"'['"${MAG}"'\t'"${WHTE}"'] '"${RED}"'\u'"${WHTE}"'@'"${CYN}"'\h '"${RESET}${BOLD}${WHTE}"'|'"${RESET} ${YEL}${PLATFORM}${RESET}"$'\n'"${PROMPT_CHAR}"

export PS1
export LS_COLORS="$LS_COLORS:ex=1;31"
