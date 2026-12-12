#!/bin/sh
# Xcode Cloud: läuft nach dem Klonen, vor dem Build.
# Derzeit nur Diagnose. Hier kämen später z. B. generierte Design-Tokens hin.
set -eu
echo "devroeber iOS – Xcode Cloud Build ${CI_BUILD_NUMBER:-lokal} (Workflow: ${CI_WORKFLOW:-?}, Branch: ${CI_BRANCH:-?})"
xcodebuild -version
