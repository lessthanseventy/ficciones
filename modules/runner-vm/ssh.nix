# `ssh runner.local` from the host: the runner VM's loopback forward. The VM makes a new host key
# on every `up`, so the key is neither kept nor checked.
_: {
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings."Host runner.local" = {
      HostName = "127.0.0.1";
      Port = 2222;
      User = "runner";
      IdentityFile = "~/.ssh/id_ed25519";
      IdentitiesOnly = "yes";
      UserKnownHostsFile = "/dev/null";
      StrictHostKeyChecking = "no";
      LogLevel = "ERROR";
    };
  };
}
