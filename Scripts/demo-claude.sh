#!/usr/bin/env bash
# Plays a short, fake Claude Code story into a running NotchHub so you can watch the
# Claude tab and the notch alerts without a real session. Touches no settings.
#   Scripts/demo-claude.sh          # full story (~25 s)
#   Scripts/demo-claude.sh clear    # end the fake sessions
set -euo pipefail

URL="http://127.0.0.1:47823/notchhub/claude"
APP="${DEMO_APP:-com.apple.Terminal}"   # the app "Open" brings forward

post() {  # post <event> <json>
  curl -sS --max-time 1 -X POST -H 'Content-Type: application/json' \
    -H "X-NotchHub-App: $APP" --data-binary "$2" "$URL/$1" >/dev/null \
    || { echo "NotchHub isn't listening on 127.0.0.1:47823 — is it running?"; exit 1; }
}

session() {  # session <id> <event> <project> [extra json fields]
  post "$2" "{\"session_id\":\"demo-$1\",\"hook_event_name\":\"$2\",\"cwd\":\"/demo/$3\"${4:+,$4}}"
}

say() { printf '\n▸ %s\n' "$1"; }

if [[ "${1:-}" == "clear" ]]; then
  for id in api web docs; do session "$id" SessionEnd x; done
  echo "Demo sessions removed."
  exit 0
fi

say "Three sessions start working (Claude tab shows spinners)"
session api UserPromptSubmit payments-api '"prompt":"Add retry logic to the webhook handler"'
session web UserPromptSubmit dashboard-web '"prompt":"Make the chart work in dark mode"'
session docs UserPromptSubmit handbook '"prompt":"Summarise the onboarding guide"'
sleep 4

say "handbook finishes → green \"Done\" alert + Tink"
session docs Stop handbook
sleep 7

say "payments-api needs approval → orange alert + Glass, ✦ badge stays by the notch"
session api Notification payments-api '"message":"Claude needs your permission to use Bash","notification_type":"permission_prompt"'
sleep 7

say "dashboard-web asks a question → second alert, badge shows 2"
session web PreToolUse dashboard-web '"tool_name":"AskUserQuestion"'
sleep 7

say "You approve payments-api → back to Working, badge drops to 1"
session api PostToolUse payments-api '"tool_name":"Bash"'
sleep 5

say "payments-api finishes → Done alert"
session api Stop payments-api

printf '\nDone. dashboard-web is still waiting for you. Run "%s clear" to remove the demo sessions.\n' "$0"
