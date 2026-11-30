# Funes, the rail companion: a Claude session over the person, with the outside world and no
# tool that changes the machine. Its wall is ./funes-settings.json (checked by
# ./funes-settings.test.sh); ./funes.md is who it is.
_: {
  home.file.".claude/funes/settings.json".source = ./funes-settings.json;
  home.file.".claude/funes/prompt.md".source = ./funes.md;
}
