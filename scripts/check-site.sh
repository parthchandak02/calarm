#!/usr/bin/env bash
# Checks that the public pages people read about CALarm still match the app: the GitHub
# Pages site in docs/ (home, support, privacy) and the App Store text in fastlane/metadata.
# No network unless --live. Runs in a second, on macOS bash 3.2 or Linux.
#
#   ./scripts/check-site.sh          Offline checks (CI on every PR, ship.sh release)
#   ./scripts/check-site.sh --live   Also fetch the live site and confirm main is deployed
#
# The site carries a review marker in docs/index.html:
#   <meta name="calarm-site-reviewed" content="ios 1.0.1; android 0.1.0">
# When MARKETING_VERSION or Android's versionName moves past it, this fails until someone
# reads the pages against the new release (calarm-site-sync skill) and bumps the marker.
# Bumping it with no other change is the record that the review found nothing to change.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

fails=0
bad() { echo "✗ $*"; fails=$((fails + 1)); }
good() { echo "✓ $*"; }

PAGES="docs/index.html docs/support.html docs/privacy.html"
for page in $PAGES; do
  [[ -f "$page" ]] || { bad "$page is missing; App Store Connect and Google link to it"; }
done

# --- Links inside the site resolve -----------------------------------------------------
broken=""
for page in docs/*.html; do
  refs=$(grep -oE '(href|src)="[^"]+"' "$page" | sed -E 's/^(href|src)="([^"]*)"$/\2/')
  for ref in $refs; do
    case "$ref" in
      http://*|https://*|mailto:*|tel:*|\#*|data:*) continue ;;
    esac
    path="${ref%%[?#]*}"
    [[ -z "$path" || "$path" == "./" || "$path" == "/" ]] && path="index.html"
    path="${path#./}"; path="${path#/}"
    [[ "$path" == */ ]] && path="${path}index.html"
    [[ -e "docs/$path" ]] || broken="$broken $page→$ref"
  done
done
if [[ -n "$broken" ]]; then bad "Broken links:$broken"; else good "Every local link and asset in docs/ resolves"; fi

for page in $PAGES; do
  for target in support.html privacy.html; do
    grep -q "href=\"$target\"" "$page" || bad "$page does not link to $target"
  done
done

# --- Store URLs point at pages that exist, on the site's own domain ---------------------
domain="$(tr -d '[:space:]' < docs/CNAME 2>/dev/null)"
url_sources="fastlane/metadata/en-US/marketing_url.txt fastlane/metadata/en-US/support_url.txt fastlane/metadata/en-US/privacy_url.txt"
urls="$(for f in $url_sources; do cat "$f" 2>/dev/null; echo; done; grep -hoE '_URL="[^"]+"' ios-app.config.sh 2>/dev/null | sed -E 's/.*="([^"]+)"/\1/')"
url_ok=1
for url in $urls; do
  host="$(echo "$url" | sed -E 's#https?://([^/]+).*#\1#')"
  file="$(echo "$url" | sed -E 's#https?://[^/]+/?##')"
  [[ -z "$file" ]] && file="index.html"
  if [[ "$host" != "$domain" ]]; then bad "$url is not on $domain (docs/CNAME)"; url_ok=0
  elif [[ ! -f "docs/$file" ]]; then bad "$url points at docs/$file, which does not exist"; url_ok=0
  fi
done
[[ $url_ok == 1 ]] && good "Store and pipeline URLs point at pages in docs/ on $domain"

# --- Facts the pages state match the code ----------------------------------------------
pbx="Calarm.xcodeproj/project.pbxproj"
ios_version="$(grep -m1 'MARKETING_VERSION = ' "$pbx" | sed -E 's/.*= ([^;]+);.*/\1/')"
ios_min="$(grep -m1 'IPHONEOS_DEPLOYMENT_TARGET = ' "$pbx" | sed -E 's/.*= ([0-9]+).*/\1/')"
android_version="$(grep -m1 'versionName = ' android/app/build.gradle.kts 2>/dev/null | sed -E 's/.*"([^"]+)".*/\1/')"

for page in docs/index.html docs/support.html fastlane/metadata/en-US/description.txt; do
  grep -q "iOS $ios_min" "$page" || bad "$page does not say iOS $ios_min (IPHONEOS_DEPLOYMENT_TARGET)"
done

# A calendar service the app talks to must be named everywhere a user decides whether to
# install it, and in the privacy policy that covers the data.
providers=""
grep -rqs "googleapis.com/auth/calendar" Calarm && providers="$providers Google"
grep -rqs "graph.microsoft.com" Calarm && providers="$providers Outlook"
for name in $providers; do
  missing=""
  for page in $PAGES fastlane/metadata/en-US/description.txt; do
    grep -qi "$name" "$page" || missing="$missing $page"
  done
  if [[ -n "$missing" ]]; then bad "The app reads $name calendars, but these never mention $name:$missing"
  else good "$name calendars are described on every page"; fi
done

# --- The release review marker ---------------------------------------------------------
marker="$(grep -oE '<meta name="calarm-site-reviewed" content="[^"]*"' docs/index.html | sed -E 's/.*content="([^"]*)"/\1/')"
reviewed_ios="$(echo "$marker" | grep -oE 'ios [^;]+' | sed 's/ios //')"
reviewed_android="$(echo "$marker" | grep -oE 'android [^;]+' | sed 's/android //')"
if [[ -z "$marker" ]]; then
  bad "docs/index.html has no <meta name=\"calarm-site-reviewed\"> marker"
else
  stale=""
  [[ "$reviewed_ios" != "$ios_version" ]] && stale="$stale iOS $ios_version (site reviewed for $reviewed_ios)"
  [[ -n "$android_version" && "$reviewed_android" != "$android_version" ]] && \
    stale="$stale Android $android_version (site reviewed for ${reviewed_android:-none})"
  if [[ -n "$stale" ]]; then
    bad "New release not yet reviewed on the site:$stale."
    echo "    Read docs/*.html and fastlane/metadata/en-US/description.txt against the CHANGELOG"
    echo "    since the last review, change what is now wrong, then set the marker in"
    echo "    docs/index.html to: ios $ios_version; android ${android_version:-none}"
    echo "    (.claude/skills/calarm-site-sync/SKILL.md walks through it)"
  else
    good "Site reviewed for iOS $ios_version, Android ${android_version:-none}"
  fi
fi

# --- Live site (scheduled CI) ------------------------------------------------------------
if [[ "${1:-}" == --live ]]; then
  for page in "" support.html privacy.html; do
    code="$(curl -s -o /dev/null -w '%{http_code}' -L --max-time 20 "https://$domain/$page")"
    if [[ "$code" == 200 ]]; then good "https://$domain/$page is up"
    else bad "https://$domain/$page returned $code"; fi
  done
  live_marker="$(curl -s -L --max-time 20 "https://$domain/" | grep -oE '<meta name="calarm-site-reviewed" content="[^"]*"' | sed -E 's/.*content="([^"]*)"/\1/')"
  if [[ "$live_marker" == "$marker" ]]; then good "The live site serves the reviewed version on main"
  else bad "The live site is reviewed for '${live_marker:-nothing}', main for '$marker': Pages has not deployed"; fi
fi

echo ""
if [[ $fails -eq 0 ]]; then echo "Site check: all good"; else echo "Site check: $fails problem(s)"; exit 1; fi
