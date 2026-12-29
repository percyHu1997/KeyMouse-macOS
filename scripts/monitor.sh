#!/bin/bash
# Run on demand, independently of the app. Only emit counters for the two app roles.
set -euo pipefail
count=${1:-5}
interval=${2:-15}
if [[ $# -gt 2 || ! "$count" =~ ^[1-9][0-9]*$ || ! "$interval" =~ ^[1-9][0-9]*$ ]]; then
    echo "Usage: $0 [samples] [interval-seconds]" >&2
    exit 2
fi
export LC_ALL=en_US.UTF-8
printf 'time,pid,role,cpu_percent,footprint_MiB,rss_MiB\n'
for ((step=0; step<count; step++)); do
    stamp=$(date '+%H:%M:%S')
    present=0
    while read -r pid rss cpu role; do
        present=1
        memory=$(vmmap -summary "$pid" 2>/dev/null | awk '
            /^Physical footprint:/ {
                n=$NF; u=substr(n,length(n),1)
                if (u=="K" || u=="M" || u=="G")
                    printf "%.2f", (n+0)*(u=="K" ? 1/1024 : (u=="G" ? 1024 : 1))
            }' || true)
        printf '%s,%s,%s,%s,%s,%s\n' "$stamp" "$pid" "$role" "$cpu" "$memory" "$rss"
    done < <(ps -axww -o pid=,rss=,%cpu=,command= | awk '
        /\/(M600 Pro|键鼠设置)\.app\/Contents\/MacOS\/M600Control( --(settings-window|menu-only))?$/ {
            printf "%s %.2f %s %s\n", $1, $2/1024, $3, ($NF=="--settings-window" ? "editor" : "menu")
        }')
    if ((present == 0)); then printf '%s,,stopped,,,\n' "$stamp"; fi
    if ((step+1 < count)); then sleep "$interval"; fi
done
