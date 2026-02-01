# switch-ssh-keys-mac

Switch between two GitHub SSH identities on macOS by:

- Updating `~/.ssh/config` (`Host github.com` → `IdentityFile ...`)
- Updating your SSH agent loaded key
- Updating global Git config (`user.name`, `user.email`)

## Setup

1) Clone the repo and make the script executable:

```bash
chmod +x ./switch_ssh_identity.sh
```

2) Create a config file and edit it for your own keys/accounts:

```bash
mkdir -p ~/.config/switch-ssh-identity
cp ./config.example ~/.config/switch-ssh-identity/config
${EDITOR:-nano} ~/.config/switch-ssh-identity/config
```

3) Ensure you have an SSH agent running in your shell:

```bash
eval "$(ssh-agent -s)"
```

## Usage

```bash
./switch_ssh_identity.sh personal
./switch_ssh_identity.sh work
```

## What it changes

- `~/.ssh/config` is backed up as `~/.ssh/config.bak.YYYYMMDDHHMMSS`
- `git config --global user.name` and `git config --global user.email` are updated

## Notes

- The script expects your `~/.ssh/config` to either already contain a `Host github.com` block or it will append one.
- If your SSH keys are passphrase-protected, `ssh-add` will prompt you.
