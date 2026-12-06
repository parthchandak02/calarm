#!/usr/bin/env bash
# Wire Outlook sign-in into a local checkout. Run once per machine that builds CALarm,
# including macmini-remote.
#
# The client ID is the "Application (client) ID" of the CALarm app registration in the
# Microsoft Entra admin center (App registrations). The registration must:
#   - set Supported account types to "Accounts in any organizational directory and
#     personal Microsoft accounts"
#   - add the iOS / macOS platform with bundle ID com.calarmapp.calarm, which gives the
#     redirect URI msauth.com.calarmapp.calarm://auth
#   - list the delegated Microsoft Graph permission Calendars.Read (plus openid, profile,
#     email, offline_access). No client secret: the app is a public client.
#
#   ./scripts/setup-microsoft-oauth.sh <client-id>
#
# Writes Config/Microsoft.local.xcconfig (gitignored), which Config/Calarm.xcconfig
# includes so Info.plist carries the ID.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
XCCONFIG="$ROOT/Config/Microsoft.local.xcconfig"

if [[ $# -lt 1 ]]; then
  echo "usage: $0 <application-client-id>" >&2
  exit 1
fi

CLIENT_ID="$(echo "$1" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
if ! [[ "$CLIENT_ID" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
  echo "ERROR: '$1' is not a client ID (expected a GUID)." >&2
  exit 1
fi

printf 'MICROSOFT_CLIENT_ID = %s\n' "$CLIENT_ID" > "$XCCONFIG"
echo "ok Outlook sign-in configured (client ${CLIENT_ID%%-*}-…)"
