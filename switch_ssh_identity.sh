#!/usr/bin/env bash

set -euo pipefail

# Print banner
cat <<'EOF'
 _____          _      _   _     _               _   __
╱  ___│        (_)    │ │ │ │   (_)             │ │ ╱ ╱
╲ `──.__      ___  ___│ │_│ │__  _ _ __   __ _  │ │╱ ╱  ___ _   _ ___
 `──. ╲ ╲ ╱╲ ╱ ╱ │╱ __│ __│ '_ ╲│ │ '_ ╲ ╱ _` │ │    ╲ ╱ _ ╲ │ │ ╱ __│
╱╲__╱ ╱╲ V  V ╱│ │ (__│ │_│ │ │ │ │ │ │ │ (_│ │ │ │╲  ╲  __╱ │_│ ╲__ ╲
╲____╱  ╲_╱╲_╱ │_│╲___│╲__│_│ │_│_│_│ │_│╲__, │ ╲_│ ╲_╱╲___│╲__, │___╱
                                          __╱ │              __╱ │
                                         │___╱              │___╱
EOF

die() {
  echo "Error: $*" >&2
  exit 1
}

usage() {
  cat <<EOF
Usage: $(basename "$0") [personal|work]

Optional config file:
  ${XDG_CONFIG_HOME:-$HOME/.config}/switch-ssh-identity/config

Tip: copy ./config.example to that path and edit.
EOF
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Missing required command: $1"
}

CONFIG_PATH="${XDG_CONFIG_HOME:-$HOME/.config}/switch-ssh-identity/config"
if [[ -f "$CONFIG_PATH" ]]; then
  # shellcheck source=/dev/null
  source "$CONFIG_PATH"
fi

# Define SSH config path and SSH key paths (override via config file)
SSH_CONFIG_PATH="${SSH_CONFIG_PATH:-$HOME/.ssh/config}"

PERSONAL_KEY="${PERSONAL_KEY:-$HOME/.ssh/id_ed25519}"
PERSONAL_GIT_NAME="${PERSONAL_GIT_NAME:-}"
PERSONAL_GIT_EMAIL="${PERSONAL_GIT_EMAIL:-}"

WORK_KEY="${WORK_KEY:-$HOME/.ssh/id_rsa_work}"
WORK_GIT_NAME="${WORK_GIT_NAME:-}"
WORK_GIT_EMAIL="${WORK_GIT_EMAIL:-}"

require_var() {
  local var_name=$1
  local var_value="${!var_name-}"
  [[ -n "$var_value" ]] || die "Missing $var_name (set it in $CONFIG_PATH)"
}

ensure_ssh_agent_available() {
  local rc=0
  if ! ssh-add -l >/dev/null 2>&1; then
    rc=$?
  fi

  # 0 = agent reachable + keys loaded
  # 1 = agent reachable + no keys loaded
  # 2 = agent not reachable / error
  if [[ $rc -eq 0 || $rc -eq 1 ]]; then
    return 0
  fi

  die "No SSH agent detected. Start one (e.g. eval \"\$(ssh-agent -s)\") and re-run."
}

switch_ssh_agent_key() {
  local key_path=$1

  [[ -f "$key_path" ]] || die "SSH key not found: $key_path"

  ensure_ssh_agent_available

  # Remove known identities (ignore errors if not loaded)
  ssh-add -d "$PERSONAL_KEY" >/dev/null 2>&1 || true
  ssh-add -d "$WORK_KEY" >/dev/null 2>&1 || true

  ssh-add "$key_path"
  echo "Added SSH key to agent: $key_path"
}

update_ssh_config() {
  local identity_file=$1

  [[ -f "$identity_file" ]] || die "SSH key not found: $identity_file"

  mkdir -p "$(dirname "$SSH_CONFIG_PATH")"
  touch "$SSH_CONFIG_PATH"
  chmod 600 "$SSH_CONFIG_PATH" 2>/dev/null || true

  local backup_path="${SSH_CONFIG_PATH}.bak.$(date +%Y%m%d%H%M%S)"
  cp "$SSH_CONFIG_PATH" "$backup_path"

  local tmp_file
  tmp_file="$(mktemp)"

  awk -v identity_file="$identity_file" '
    function print_identity() {
      print "  IdentityFile " identity_file
      updated = 1
    }

    BEGIN {
      in_target = 0
      updated = 0
    }

    $1 == "Host" {
      # Leaving the previous Host block; if it was our target and no IdentityFile
      # existed, append one before the next block starts.
      if (in_target && !updated) {
        print_identity()
      }

      in_target = 0
      updated = 0

      for (i = 2; i <= NF; i++) {
        if ($i == "github.com") {
          in_target = 1
        }
      }

      print $0
      next
    }

    in_target && $1 == "IdentityFile" {
      if (!updated) {
        print_identity()
      }
      next
    }

    { print $0 }

    END {
      if (in_target && !updated) {
        print_identity()
      }
    }
  ' "$SSH_CONFIG_PATH" > "$tmp_file"

  if ! grep -qE '^[[:space:]]*Host[[:space:]]+github\\.com([[:space:]]|$)' "$SSH_CONFIG_PATH"; then
    cat >>"$tmp_file" <<EOF

Host github.com
  HostName github.com
  User git
  IdentityFile $identity_file
  IdentitiesOnly yes
EOF
  fi

  mv "$tmp_file" "$SSH_CONFIG_PATH"
  echo "Updated SSH config: $SSH_CONFIG_PATH (backup: $backup_path)"
}

update_git_config() {
  local username=$1
  local email=$2

  git config --global user.name "$username"
  git config --global user.email "$email"
  echo "Updated Git global config: user.name=$username, user.email=$email"
}

main() {
  if [[ $# -ne 1 ]]; then
    usage
    exit 1
  fi

  case "$1" in
    -h|--help|help)
      usage
      return 0
      ;;
    personal)
      require_cmd awk
      require_cmd git
      require_cmd ssh-add

      require_var PERSONAL_GIT_NAME
      require_var PERSONAL_GIT_EMAIL

      update_ssh_config "$PERSONAL_KEY"
      switch_ssh_agent_key "$PERSONAL_KEY"
      update_git_config "$PERSONAL_GIT_NAME" "$PERSONAL_GIT_EMAIL"
      ;;
    work)
      require_cmd awk
      require_cmd git
      require_cmd ssh-add

      require_var WORK_GIT_NAME
      require_var WORK_GIT_EMAIL

      update_ssh_config "$WORK_KEY"
      switch_ssh_agent_key "$WORK_KEY"
      update_git_config "$WORK_GIT_NAME" "$WORK_GIT_EMAIL"
      ;;
    *)
      usage
      exit 1
      ;;
  esac
}

main "$@"
