# agenix rules: which public keys each secret is encrypted to (agenix -e <name>.age reads this
# file). Decrypted at home:switch with the matching private key (identityPaths defaults to
# ~/.ssh/id_ed25519). These are PUBLIC keys, safe to commit; so are the *.age files.
let
  # This box — ~/.ssh/id_ed25519.pub.
  andrew = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIH5nX7KoAVzS9v+ByfpGkk1A+mLV9L8d2PP9aZ9mZuyS andrew@lessthanseventy.com";

  # Every recipient that should be able to decrypt (add future machines here).
  all = [ andrew ];
in
{
  # ollama.com API key — read non-interactively by dbx, so it lives here rather
  # than rbw (needs interactive unlock). Rotate with `agenix -e secrets/ollama-api-key.age`.
  "ollama-api-key.age".publicKeys = all;
  # The first bot's token: Funes sends and reads his Telegram through it (modules/agents/funes-telegram.sh).
  "telegram-bot-token.age".publicKeys = all;
  # Asterion's own Telegram bot (a second bot @BotFather made, named Asterion), seeded into the app's
  # user://.
  "asterion-telegram-token.age".publicKeys = all;
  # dbx connections that must not sit in this public repo (prod hosts, users, passwords): a JSON
  # array in dbx's connection shape, seeded create-if-absent at every `dbx-desktop` launch by
  # modules/desktop/scripts/dbx-seed.sh. Optional — the flake skips it until the file exists.
  "dbx-connections.age".publicKeys = all;
  # The work calendar's private .ics link, seeded into Asterion's calendar feed (modules/agents/asterion-seed.sh).
  "calendar-work.age".publicKeys = all;
  # A Zoho Mail app-specific password. Read by nothing and not wired at switch; can be deleted.
  "zoho-mail-password.age".publicKeys = all;
  # Plaid: Asterion reads the bank's transactions, read-only, straight from $XDG_RUNTIME_DIR/agenix. The access token is the one linked account's.
  "plaid-client-id.age".publicKeys = all;
  "plaid-secret.age".publicKeys = all;
  "plaid-access-token.age".publicKeys = all;
  # A long-lived Claude login from `claude setup-token`: every per-project Claude profile signs in
  # with it, so no profile refreshes a credentials file the others share.
  "claude-oauth-token.age".publicKeys = all;
}
