#!/bin/zsh
# Mac unit tests without a test host and without testmanagerd, for when `xcodebuild test` hangs (2026-12-24). Build first:
#   xcodebuild build-for-testing -project TCGCollection.xcodeproj -scheme TCGCollection -destination 'platform=macOS' -derivedDataPath build
# then:  scripts/direct-test.sh <checkout> [TCGCollectionTests.<Suite> ...]     (no suite: every test)
# The app is not launched: two tests that need it fail (CLAUDE.md, "Efficiency steps 3 to 6").
X=/Applications/Xcode.app/Contents/Developer; B=$1/build/Build/Products/Debug/TCGCollection2.app/Contents; shift
S=(); (( $# )) && S=(-XCTest "${(j:,:)@}")
env -i HOME=$HOME PATH=/usr/bin:/bin TMPDIR=$TMPDIR ${(f)"$(env | grep '^TCG_')"} DYLD_FRAMEWORK_PATH=$X/Platforms/MacOSX.platform/Developer/Library/Frameworks \
  DYLD_LIBRARY_PATH=$B/MacOS:$X/Platforms/MacOSX.platform/Developer/usr/lib $X/usr/bin/xctest $S $B/PlugIns/TCGCollectionTests.xctest 2>&1
