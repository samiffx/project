#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

PLIST="ThreeOneOSSix/Info.plist"
PROJECT="ThreeOneOSSix.xcodeproj/project.pbxproj"

# A stale AppReleaseDisplayVersion (3.1.4) used to make the update checker
# report a newer version forever. Keep the single source of truth.
if /usr/libexec/PlistBuddy -c "Print :AppReleaseDisplayVersion" "$PLIST" >/dev/null 2>&1; then
  echo "FAIL: Info.plist still contains AppReleaseDisplayVersion" >&2
  exit 1
fi

PLIST_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$PLIST")
PROJECT_VERSION=$(grep -m1 "MARKETING_VERSION = " "$PROJECT" | sed -E 's/.*MARKETING_VERSION = ([^;]+);.*/\1/')
if [[ "$PLIST_VERSION" != "$PROJECT_VERSION" ]]; then
  echo "FAIL: Info.plist version $PLIST_VERSION != project $PROJECT_VERSION" >&2
  exit 1
fi

PLIST_BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$PLIST")
PROJECT_BUILD=$(grep -m1 "CURRENT_PROJECT_VERSION = " "$PROJECT" | sed -E 's/.*CURRENT_PROJECT_VERSION = ([^;]+);.*/\1/')
if [[ "$PLIST_BUILD" != "$PROJECT_BUILD" ]]; then
  echo "FAIL: Info.plist build $PLIST_BUILD != project $PROJECT_BUILD" >&2
  exit 1
fi

# Localization keys must be identical across the three language bundles;
# a missing key renders the raw key string in the UI.
bash "Tests/check_strings_alignment.sh"

SOURCES=(
  "ThreeOneOSSix/helpers/SupportPolicy.swift"
  "ThreeOneOSSix/helpers/LaunchServicesStore.swift"
  "ThreeOneOSSix/helpers/ContainerBrowserLogic.swift"
  "ThreeOneOSSix/helpers/FileBrowserMetadata.swift"
  "ThreeOneOSSix/helpers/CleanerCatalog.swift"
  "ThreeOneOSSix/helpers/CleanerSafetyPolicy.swift"
  "ThreeOneOSSix/helpers/CleanerHistory.swift"
  "ThreeOneOSSix/helpers/ActivityHistory.swift"
  "ThreeOneOSSix/helpers/AltStoreSourceAdapter.swift"
  "ThreeOneOSSix/helpers/AppVersionComparison.swift"
  "ThreeOneOSSix/helpers/PackageRepositoryModels.swift"
  "ThreeOneOSSix/helpers/PatchProjectModels.swift"
  "ThreeOneOSSix/helpers/PatchDraftService.swift"
  "ThreeOneOSSix/helpers/PatchDraftCoordinator.swift"
  "ThreeOneOSSix/helpers/ExternalDocumentInbox.swift"
  "ThreeOneOSSix/helpers/AirLiftPolicy.swift"
  "ThreeOneOSSix/helpers/BackupCenter.swift"
  "ThreeOneOSSix/helpers/SQLiteSidecarPolicy.swift"
  "ThreeOneOSSix/helpers/Pathleak.swift"
  "ThreeOneOSSix/helpers/WallpaperLabModels.swift"
  "ThreeOneOSSix/helpers/TaskCancellation.swift"
  "ThreeOneOSSix/helpers/TempSpaceRegistry.swift"
  "ThreeOneOSSix/helpers/TextPagination.swift"
  "ThreeOneOSSix/helpers/AppUpdateChecker.swift"
  "Tests/main.swift"
)

MISSING=0
for f in "${SOURCES[@]}"; do
  if [[ ! -f "$f" ]]; then
    echo "MISSING FILE: pwd=$(pwd) path=$f" >&2
    MISSING=1
  fi
done
if [[ "$MISSING" -ne 0 ]]; then
  echo "Top-level entries:" >&2
  ls -la >&2
  exit 1
fi

swiftc -O \
  "${SOURCES[@]}" \
  -o "$TMP/policy-tests"

"$TMP/policy-tests"
