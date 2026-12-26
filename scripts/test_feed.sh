#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d "${TMPDIR:-/tmp}/byra_tests.XXXXXXXX")"
trap 'rm -rf "$out"' EXIT
swiftc -parse-as-library CampusBoard/{CampusTime,PublicHTTP,OfficialFeed,ChannelCatalog,FeedModels,FeedStore,AppUpdate,ActivityMetrics,ReleaseReminder}.swift Tests/FeedChecks.swift -o "$out/check"
"$out/check" "$@"
