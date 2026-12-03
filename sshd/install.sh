#!/bin/bash
# Installs hardening.conf as a drop-in for the macOS SSH server (Remote
# Login). Needs sudo. Does nothing when the installed file is up to date.
#
# No restart: launchd starts a new sshd for each connection, so the next
# connection reads the new config. Open sessions stay open.
set -euo pipefail

DOTFILES="$HOME/dotfiles"

source "$DOTFILES/lib.sh"

SRC="$DOTFILES/sshd/hardening.conf"
DST="/etc/ssh/sshd_config.d/000-hardening.conf"
AUTHORIZED_KEYS="$HOME/.ssh/authorized_keys"

if cmp -s "$SRC" "$DST"; then
  echo "sshd hardening is up to date: $DST"
  exit 0
fi

# hardening.conf turns off password login. Without a public key in
# authorized_keys, nobody can log in over SSH.
if [ ! -s "$AUTHORIZED_KEYS" ]; then
  warn "$AUTHORIZED_KEYS is missing or empty. After this install, SSH logins to this Mac fail until you add a public key to that file."
  if ! confirm "Install the sshd hardening anyway?"; then
    warn "Skipped the sshd hardening"
    exit 0
  fi
fi

PREVIOUS=""
if [ -f "$DST" ]; then
  PREVIOUS="$(mktemp)"
  trap 'rm -f "$PREVIOUS"' EXIT
  cp "$DST" "$PREVIOUS"
fi

# Copy, do not symlink: sshd runs as root and must not read a config that a
# process without root can edit.
sudo install -m 644 -o root -g wheel "$SRC" "$DST"

# sshd -t checks the full config. If it fails, put the old state back so a
# bad file cannot block new connections.
if ! sudo /usr/sbin/sshd -t; then
  if [ -n "$PREVIOUS" ]; then
    sudo install -m 644 -o root -g wheel "$PREVIOUS" "$DST"
  else
    sudo rm -f "$DST"
  fi
  fail "sshd rejected $SRC. Restored the previous state."
fi

echo "Installed sshd hardening: $DST"
