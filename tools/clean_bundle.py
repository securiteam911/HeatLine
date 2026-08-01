#!/usr/bin/env python3
"""Strip the Xcode-template junk out of HeatLine's bundle configuration.

WHY THIS IS A SCRIPT AND NOT A ONE-OFF EDIT
-------------------------------------------
An Xcode session with this project open re-adds all of it. Observed during the
build: the cleanup was applied at 21:35 and Xcode had put the push entitlement,
the ATS/background-modes Info.plist, a generic camera usage string and the whole
Firebase SPM package back by 22:04 — and Firebase's resource bundles then ship
inside the .app even though no source file imports it.

So this is idempotent and safe to re-run. Run it after closing Xcode, and again
before archiving:

    python3 tools/clean_bundle.py && python3 tools/clean_bundle.py --verify

What it removes, and why each one fails the quality gate:

  * Firebase SPM (Auth + Database + Messaging, 13 transitive packages incl.
    GoogleAppMeasurement and a Google ads SDK) — no source imports it, and the
    build is specified as zero-dependency.
  * <App>.entitlements + CODE_SIGN_ENTITLEMENTS — declares push, which this app
    does not use. Local notifications need no entitlement.
  * Info.plist — NSAppTransportSecurity and UIBackgroundModes, neither of which
    any code needs. Everything required is generated from INFOPLIST_KEY_*.
  * INFOPLIST_KEY_NSCameraUsageDescription — the app has no camera, and the
    string was the banned generic placeholder.
  * ENABLE_APP_SANDBOX / ENABLE_USER_SELECTED_FILES — macOS-scoped.
  * SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor — silently makes every
    unannotated engine type MainActor-bound, which breaks the actor-based
    conditions repository and every detached encode.
"""

import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PBX = os.path.join(ROOT, "HeatLine.xcodeproj", "project.pbxproj")
STRAY_FILES = [
    os.path.join(ROOT, "HeatLine", "HeatLine.entitlements"),
    os.path.join(ROOT, "HeatLine", "Info.plist"),
    os.path.join(ROOT, "HeatLine", "ContentView.swift"),
    os.path.join(ROOT, "HeatLine.xcodeproj", "project.xcworkspace",
                 "xcshareddata", "swiftpm", "Package.resolved"),
]

LOCATION_USAGE = (
    '"Heat Line reads the temperature, humidity, wind and cloud at your '
    'coordinates to compute the heat stress where you are working. Without it '
    'the sun load cannot be computed and readings are shade estimates.";'
)


def clean(source: str) -> str:
    s = source

    # --- Firebase / any SPM dependency, at every site ------------------------
    s = re.sub(r"/\* Begin PBXBuildFile section \*/.*?"
               r"/\* End PBXBuildFile section \*/\n\n", "", s, flags=re.S)
    s = re.sub(r"\n\t+[0-9A-F]{24} /\* \w+ in Frameworks \*/,", "", s)
    s = re.sub(r"\n\t\t\tpackageProductDependencies = \(.*?\n\t\t\t\);", "", s, flags=re.S)
    s = re.sub(r"\n\t\t\tpackageReferences = \(.*?\n\t\t\t\);", "", s, flags=re.S)
    s = re.sub(r"/\* Begin XCRemoteSwiftPackageReference section \*/.*?"
               r"/\* End XCRemoteSwiftPackageReference section \*/\n\n", "", s, flags=re.S)
    s = re.sub(r"/\* Begin XCSwiftPackageProductDependency section \*/.*?"
               r"/\* End XCSwiftPackageProductDependency section \*/\n", "", s, flags=re.S)

    # --- The Info.plist membership exception, once the file is gone ----------
    s = re.sub(r"/\* Begin PBXFileSystemSynchronizedBuildFileExceptionSet section \*/.*?"
               r"/\* End PBXFileSystemSynchronizedBuildFileExceptionSet section \*/\n\n",
               "", s, flags=re.S)
    s = re.sub(r"\n\t\t\texceptions = \(\n\t+[0-9A-F]{24} /\* Exceptions[^\n]*\n\t\t\t\);",
               "", s)

    # --- Target-level settings that must not exist ---------------------------
    for pattern in [
        r"\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = [^;]+;",
        r"\n\t\t\t\tINFOPLIST_FILE = [^;]+;",
        r"\n\t\t\t\tINFOPLIST_KEY_NSCameraUsageDescription = [^;]+;",
        r"\n\t\t\t\tENABLE_APP_SANDBOX = YES;",
        r"\n\t\t\t\tENABLE_USER_SELECTED_FILES = readonly;",
    ]:
        s = re.sub(pattern, "", s)

    # --- Settings that must hold a specific value ---------------------------
    s = s.replace("SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor;",
                  "SWIFT_DEFAULT_ACTOR_ISOLATION = nonisolated;")
    s = re.sub(r"INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = [^;]+;",
               "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = "
               "UIInterfaceOrientationPortrait;", s)

    # --- Settings that must exist -------------------------------------------
    if "INFOPLIST_KEY_ITSAppUsesNonExemptEncryption" not in s:
        s = re.sub(r"(\n\t\t\t\tGENERATE_INFOPLIST_FILE = YES;)",
                   r"\1"
                   "\n\t\t\t\tINFOPLIST_KEY_CFBundleDisplayName = \"Heat Line\";"
                   "\n\t\t\t\tINFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO;"
                   "\n\t\t\t\tINFOPLIST_KEY_NSLocationWhenInUseUsageDescription = "
                   + LOCATION_USAGE, s)
    # G1 greps project AND target level, so both must carry the same value.
    if s.count("IPHONEOS_DEPLOYMENT_TARGET") < 4:
        s = re.sub(r"(\n\t\t\t\tGCC_WARN_UNUSED_VARIABLE = YES;)",
                   r"\1\n\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 16.0;", s)
    return s


CHECKS = [
    ("no SPM dependency", lambda s: "XCRemoteSwiftPackageReference" not in s),
    ("no Firebase reference", lambda s: "Firebase" not in s),
    ("no CODE_SIGN_ENTITLEMENTS", lambda s: "CODE_SIGN_ENTITLEMENTS" not in s),
    ("no INFOPLIST_FILE", lambda s: not re.search(r"^\s*INFOPLIST_FILE = ", s, re.M)),
    ("no camera usage string", lambda s: "NSCameraUsageDescription" not in s),
    ("actor isolation is nonisolated",
     lambda s: s.count("SWIFT_DEFAULT_ACTOR_ISOLATION = nonisolated;") == 2),
    ("portrait only on iPhone",
     lambda s: s.count("UISupportedInterfaceOrientations_iPhone = "
                       "UIInterfaceOrientationPortrait;") == 2),
    ("encryption declaration present",
     lambda s: s.count("INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO;") == 2),
    ("location usage string present",
     lambda s: s.count("INFOPLIST_KEY_NSLocationWhenInUseUsageDescription") == 2),
    ("deployment target at project and target level",
     lambda s: s.count("IPHONEOS_DEPLOYMENT_TARGET = 16.0;") == 4),
]


def main() -> int:
    verify_only = "--verify" in sys.argv
    source = open(PBX).read()

    if not verify_only:
        removed = [p for p in STRAY_FILES if os.path.exists(p)]
        for path in removed:
            os.remove(path)
        if removed:
            print("removed: " + ", ".join(os.path.basename(p) for p in removed))
        cleaned = clean(source)
        if cleaned != source:
            open(PBX, "w").write(cleaned)
            print("project.pbxproj rewritten")
        else:
            print("project.pbxproj already clean")
        source = cleaned

    stray = [p for p in STRAY_FILES if os.path.exists(p)]
    failures = [name for name, check in CHECKS if not check(source)]
    for name, check in CHECKS:
        print(("  ok   " if check(source) else "  FAIL ") + name)
    if stray:
        print("  FAIL stray files: " + ", ".join(os.path.basename(p) for p in stray))

    if failures or stray:
        print("\nFAILED — if Xcode is open on this project it will keep "
              "re-adding these. Close it, then re-run.")
        return 1
    print("\nbundle configuration clean")
    return 0


if __name__ == "__main__":
    sys.exit(main())
