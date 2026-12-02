#!/usr/bin/env zsh
# zshrc's `claude` runs under a project's profile, with the shared token, inside that project's home only
emulate -R zsh
here=${0:A:h}
tmp=$(mktemp -d)
trap 'rm -rf $tmp' EXIT
mkdir -p $tmp/.claude-profiles $tmp/projects/bounty_research/.worktrees/t1 $tmp/projects/bounty_research2 $tmp/run/agenix
printf 'projects/bounty_research\tbounty_research\n' > $tmp/.claude-profiles/homes
print -n TOKEN > $tmp/run/agenix/claude-oauth-token
function systemd-run() {
  local fd=${CLAUDE_CODE_OAUTH_TOKEN_FILE_DESCRIPTOR:-}
  print -r -- "${CLAUDE_CONFIG_DIR:-none} ${fd:+$(<&$fd)}${fd:-none} ${CLAUDE_CODE_OAUTH_TOKEN:-unset}"
}
eval "$(sed -n '/^function claude() {/,/^}/p' $here/zshrc)"
HOME=$tmp XDG_RUNTIME_DIR=$tmp/run
unset CLAUDE_CONFIG_DIR CLAUDE_CODE_OAUTH_TOKEN TMUX
bad=0
is() {
  if [[ $2 == $3 ]]; then print "ok    $1"; else
    print "WRONG $1: got '$2', want '$3'"
    bad=1
  fi
}
prof="$tmp/.claude-profiles/bounty_research TOKEN3 unset"
cd $tmp/projects/bounty_research; is "the project's home" "$(claude)" $prof
cd $tmp/projects/bounty_research/.worktrees/t1; is "a worktree under it" "$(claude)" $prof
cd $tmp/projects/bounty_research2; is "a sibling with the same prefix" "$(claude)" "none none unset"
cd $tmp; is "outside every project" "$(claude)" "none none unset"
cd $tmp/projects/bounty_research; is "a profile set by hand wins" "$(CLAUDE_CONFIG_DIR=/x claude)" "/x none unset"
claude >/dev/null; is "nothing leaks into the shell" "${CLAUDE_CONFIG_DIR:-unset} ${CLAUDE_CODE_OAUTH_TOKEN_FILE_DESCRIPTOR:-unset}" "unset unset"
rm $tmp/run/agenix/claude-oauth-token
is "no token decrypted yet" "$(claude)" "$tmp/.claude-profiles/bounty_research none unset"
exit $bad
