#!/usr/bin/env bash
# Print one Markdown section for each `dif results <id> --json` file given
# as an argument. Shape: dif analytics contract, section 3.1.

set -euo pipefail

jq -r '
  def f1: (. < 0) as $neg
    | ((if $neg then -. else . end) * 10 | round) as $n
    | (if $neg and $n != 0 then "-" else "" end) + "\($n / 10 | floor).\($n % 10)";
  def lift: if . == null then "n/a" else (if . > 0 then "+" else "" end) + f1 + "%" end;
  def ci: if . == null then "n/a" else "\(.[0] | lift) to \(.[1] | lift)" end;
  def p: if . == null then "n/a" else tostring end;

  . as $r
  | ($r.arms | map("\(.id) \(.users)") | join(", ")) as $users
  | "### `\($r.experiment)`: \($r.verdict | gsub("_"; " "))\n\n"
    + "\($r.days) days, users: \($users).\n"
    + (if $r.srm.tripped then "\n**Warning:** the traffic split looks wrong (sample ratio mismatch, p=\($r.srm.p_value | p)). Do not trust these numbers.\n" else "" end)
    + ($r.reasons | map("\n- " + .) | join(""))
    + "\n\n| Metric | Variant | Users | Lift | 95% interval | p-value |\n| --- | --- | ---: | ---: | --- | ---: |\n"
    + ([$r.metrics[] | . as $m
        | if $m.status == "not_analyzed" then
            "| `\($m.id)` (\($m.role)) | | | | \($m.reason // "not analyzed") | |"
          elif $m.status == "insufficient_data" then
            "| `\($m.id)` (\($m.role)) | | | | insufficient data | |"
          else
            $m.arms[] | select(has("lift") or has("p_value"))
            | "| `\($m.id)` (\($m.role)) | \(.id) | \(.users) | \(.lift | lift) | \(.ci95 | ci) | \(.p_value | p) |"
          end] | join("\n"))
    + "\n"
' "$@"
