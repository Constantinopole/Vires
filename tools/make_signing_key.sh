#!/bin/bash
# Creates the permanent signing key for Vires, once, on your own computer.
# Android only accepts an update that is signed with the same key as the installed app.
#
#   bash make_signing_key.sh
#
# It writes a folder called vires-signing-key in your home folder and sends nothing anywhere.
set -euo pipefail

DIR="${1:-$HOME/vires-signing-key}"
if [ -e "$DIR" ]; then
  echo "$DIR already exists, so nothing was changed. A new key would break updates for the installed app."
  exit 1
fi
command -v openssl > /dev/null || { echo "Please install openssl first: sudo apt install openssl"; exit 1; }

umask 077 # only you can read these files
mkdir -p "$DIR"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

export KEY_PASSWORD
KEY_PASSWORD=$(openssl rand -hex 24)
openssl req -x509 -newkey rsa:4096 -sha256 -days 20000 -nodes -subj "/CN=Vires" \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2> /dev/null
openssl pkcs12 -export -name vires -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -out "$DIR/vires.p12" -passout env:KEY_PASSWORD

base64 -w 0 "$DIR/vires.p12" > "$DIR/VIRES_KEY.txt"
printf '%s' "$KEY_PASSWORD" > "$DIR/VIRES_KEY_PASSWORD.txt"

cat <<DONE
The key is ready in $DIR

1. On GitHub, open the Vires repository: Settings > Secrets and variables > Actions.
2. Press "New repository secret" and add these two. Each value is the whole text of the file:
     VIRES_KEY            from VIRES_KEY.txt
     VIRES_KEY_PASSWORD   from VIRES_KEY_PASSWORD.txt
3. Copy the folder somewhere safe, such as a USB stick. If you lose it and the secrets,
   you can never update the installed app again.

Never upload these files to the repository or send them to anyone.
DONE
