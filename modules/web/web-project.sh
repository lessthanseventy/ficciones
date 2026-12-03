#!/usr/bin/env bash
# One HTTP answer on stdin/stdout (a systemd Accept=yes socket): what babylon's board says of the project named
# in the X-Project header, as JSON: its work, who is working in it, and its last gate.
# A ticket in try is landed. The board keeps only what is open or done in the last six hours, so an older gate is not on it.
set -euo pipefail
name=
while IFS= read -r line && [ -n "${line%$'\r'}" ]; do
	case ${line,,} in x-project:*) name=$(sed 's/^[^:]*: *//; s/\r$//' <<<"$line") ;; esac
done

reply() {
	printf 'HTTP/1.1 %s\r\nContent-Type: application/json\r\nCache-Control: no-store\r\nContent-Length: %s\r\nConnection: close\r\n\r\n%s' \
		"$1" "$(printf %s "$2" | wc -c)" "$2"
}

[[ $name =~ ^[A-Za-z0-9._-]+$ ]] || {
	reply '400 Bad Request' '{}'
	exit 0
}

body=$(jq -c --arg name "$name" '
  def title: .short // .title;
  def landed: .status == "done" or .status == "try";
  [.tickets[] | select(.repo == $name and .kind == "ticket")] as $t
  | {
      name: $name,
      work: {
        open: ([$t[] | select(landed | not)] | length),
        doing: [$t[] | select(.status == "doing") | {id, title: title}],
        goals: [
          .tickets as $all
          | ($t | map(.epic_id) | map(select(. != null)) | unique[]) as $e
          | ($all[] | select(.id == $e and .status != "done")) as $epic
          | {
              id: $epic.id, title: ($epic | title),
              done: ([$all[] | select(.epic_id == $e and landed)] | length),
              total: ([$all[] | select(.epic_id == $e)] | length)
            }
        ]
      },
      sessions: (
        [$t[] | select(.status == "doing" and .claimed_by != null) | .claimed_by] as $held
        | [.plan.now[]? | select(.repo == $name)
          | {name: "#\(.ticket) \(.short // .title)", state: (.session.state // .state),
             said: ([.session.said, .session.doing | select(. != null and . != "")] | first)}]
        + [.projects[]? | select(.repos | index($name)) | .sessions[]?
          | select(.pane as $p | $held | index($p) | not)
          | {name: (.name // .goal // .id), state: (.state // null), said: (.goal // null)}]
      ),
      gate: (
        [$t[] | {ticket: .id, gate: ([.runs[-1].stages[]? | select(.name == "gate" and .ended_at != null)] | last)} | select(.gate != null)]
        | sort_by(.gate.ended_at) | last
        | if . == null then null
          else {ticket, at: .gate.ended_at, result: .gate.result, took: .gate.detail} end
      )
    }' "${WEB_BOARD:?}")
reply '200 OK' "$body"
