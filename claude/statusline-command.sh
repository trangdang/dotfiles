#!/bin/sh
# Claude Code status line: token usage, context %, and estimated API cost

input=$(cat)

model_id=$(echo "$input" | jq -r '.model.id // "unknown"')
display_name=$(echo "$input" | jq -r '.model.display_name // .model.id // "unknown"')
effort=$(echo "$input" | jq -r '.effort.level // empty')
total_in=$(echo "$input" | jq -r '.context_window.total_input_tokens // 0')
total_out=$(echo "$input" | jq -r '.context_window.total_output_tokens // 0')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
cache_write=$(echo "$input" | jq -r '.context_window.current_usage.cache_creation_input_tokens // 0')
cache_read=$(echo "$input" | jq -r '.context_window.current_usage.cache_read_input_tokens // 0')

# Pricing per million tokens (updated 2026-07-30, per claude.com/pricing)
# claude-haiku-4-5: $1 input, $5 output, $1.25 cache write, $0.10 cache read
# claude-opus (4.5-5): $5 input, $25 output, $6.25 cache write, $0.50 cache read
# claude-sonnet-5: $3 input, $15 output, $3.75 cache write, $0.30 cache read
#   NOTE: Sonnet 5 has introductory pricing of $2/$10/$2.50/$0.20 through
#   2026-08-31; implemented here is the standard pricing after that.
case "$model_id" in
  *haiku*)
    price_in=1.00; price_out=5.00; price_cw=1.25; price_cr=0.10 ;;
  *opus*)
    price_in=5.00; price_out=25.00; price_cw=6.25; price_cr=0.50 ;;
  *)
    # Default: sonnet pricing
    price_in=3.00; price_out=15.00; price_cw=3.75; price_cr=0.30 ;;
esac

cost=$(echo "$total_in $total_out $cache_write $cache_read $price_in $price_out $price_cw $price_cr" | awk '{
  in_tok=$1; out_tok=$2; cw=$3; cr=$4
  p_in=$5; p_out=$6; p_cw=$7; p_cr=$8
  regular_in = in_tok - cw - cr
  if (regular_in < 0) regular_in = 0
  cost = (regular_in * p_in + out_tok * p_out + cw * p_cw + cr * p_cr) / 1000000
  printf "%.4f", cost
}')

# Format token counts with K suffix
fmt_tokens() {
  echo "$1" | awk '{
    if ($1 >= 1000) printf "%.1fK", $1/1000
    else printf "%d", $1
  }'
}

in_fmt=$(fmt_tokens "$total_in")
out_fmt=$(fmt_tokens "$total_out")

parts="up:${in_fmt} dn:${out_fmt}"

if [ -n "$used_pct" ]; then
  ctx=$(printf "%.0f" "$used_pct")
  parts="$parts ctx:${ctx}%"
fi

GREEN='\033[38;2;152;195;121m'         # model name
C_CYAN="\033[38;2;86;182;194m"         # project name
PURPLE='\033[35m'                      # branch name
RESET='\033[0m'

model_display="${GREEN}${display_name}${RESET}"
[ -n "$effort" ] && model_display="$model_display ($effort)"

# Fish-style path shortening: abbreviate each intermediate dir to its first char
cwd=$(pwd)
if [ "${cwd#$HOME}" != "$cwd" ]; then
  cwd="~${cwd#$HOME}"
fi
fish_path=$(printf '%s' "$cwd" | awk -F'/' '{
  result = ""
  for (i = 1; i <= NF; i++) {
    if (i == NF) {
      result = result $i
    } else if (i == 1) {
      result = ($i == "") ? "/" : $i "/"
    } else {
      result = result substr($i, 1, 1) "/"
    }
  }
  print result
}')

branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

if [ -n "$branch" ]; then
  printf "%s \$%s - %b - %b on %b" "$parts" "$cost" "$model_display" "${C_CYAN}${fish_path}${RESET}" "${PURPLE}${branch}${RESET}"
else
  printf "%s \$%s - %b - %b" "$parts" "$cost" "$model_display" "${C_CYAN}${fish_path}${RESET}"
fi
