#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Creates a local self-signed code-signing certificate ("DeepSeekBar Dev") in the
# login keychain. A stable signing identity keeps the app's code signature — and
# therefore its Keychain access rights — unchanged across rebuilds, so macOS stops
# asking for the login password every time the app is rebuilt.
set -euo pipefail

IDENTITY="${DEEPSEEKBAR_SIGN_IDENTITY:-DeepSeekBar Dev}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -p codesigning "$KEYCHAIN" 2>/dev/null | grep -qF "\"$IDENTITY\""; then
  echo "Signing identity already exists: $IDENTITY"
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/req.cnf" <<CONF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $IDENTITY
[ext]
basicConstraints = critical, CA:FALSE
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONF

openssl req -x509 -newkey rsa:2048 -nodes \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -days 3650 \
  -config "$TMP/req.cnf" >/dev/null 2>&1

# `security import` only parses traditional RSA PEM keys (not PKCS#8).
openssl rsa -in "$TMP/key.pem" -out "$TMP/key-rsa.pem" >/dev/null 2>&1

security import "$TMP/cert.pem" -k "$KEYCHAIN" -f openssl -t cert >/dev/null
security import "$TMP/key-rsa.pem" -k "$KEYCHAIN" -f openssl -t priv -A >/dev/null

if security find-identity -p codesigning "$KEYCHAIN" 2>/dev/null | grep -qF "\"$IDENTITY\""; then
  echo "Created signing identity: $IDENTITY"
else
  echo "error: failed to create signing identity" >&2
  exit 1
fi
