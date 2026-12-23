#!/usr/bin/env bash
# Lists every jvm.* metric the collector received, with the LAST value of each attribute set.
#
# Usage: scripts/list-metrics.sh [file] [prefix]
#   file   default: out/metrics.jsonl
#   prefix default: jvm.
#
# Columns: metric, attributes, value (int/double, or count/sum for histograms)
set -euo pipefail
cd "$(dirname "$0")/.."
FILE="${1:-out/metrics.jsonl}"
PREFIX="${2:-jvm.}"

jq -r --arg prefix "$PREFIX" '
  .resourceMetrics[].scopeMetrics[].metrics[]
  | select(.name | startswith($prefix))
  | .name as $n
  | (.sum // .gauge // .histogram) as $d
  | $d.dataPoints[]
  | [ $n,
      ([.attributes[]? | "\(.key)=\(.value | to_entries[0].value)"] | join(",")),
      (if .asInt != null then .asInt
       elif .asDouble != null then .asDouble
       else "count=\(.count) sum=\(.sum)" end | tostring) ]
  | @tsv' "$FILE" \
| awk -F'\t' '{ last[$1 "\t" $2] = $3 } END { for (k in last) print k "\t" last[k] }' \
| sort \
| column -t -s $'\t'
