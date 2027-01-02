#!/usr/bin/env python3
import argparse
import hashlib
import os
import plistlib
import re
import sys
from pathlib import Path
from typing import Any

_SAFE_RE = re.compile(r"^[A-Za-z0-9_.\-/]+$")

SCHEME_TEMPLATE = """<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
    <BuildActionEntries>
      <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
        <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="APP_TARGET_ID" BuildableName="DesktopItemsSampleApp.app" BlueprintName="DesktopItemsMacHost" ReferencedContainer="container:DesktopItemsSampleApp.xcodeproj"/>
      </BuildActionEntry>
    </BuildActionEntries>
  </BuildAction>
  <TestAction buildConfiguration="Debug" shouldUseLaunchSchemeArgsEnv="YES">
    <Testables>
      <TestableReference skipped="NO">
        <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="TEST_TARGET_ID" BuildableName="DesktopItemsSampleAppUITests.xctest" BlueprintName="DesktopItemsSampleAppUITests" ReferencedContainer="container:DesktopItemsSampleApp.xcodeproj"/>
      </TestableReference>
    </Testables>
    <MacroExpansion>
      <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="APP_TARGET_ID" BuildableName="DesktopItemsSampleApp.app" BlueprintName="DesktopItemsMacHost" ReferencedContainer="container:DesktopItemsSampleApp.xcodeproj"/>
    </MacroExpansion>
  </TestAction>
  <LaunchAction buildConfiguration="Debug" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">
    <BuildableProductRunnable runnableDebuggingMode="0">
      <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="APP_TARGET_ID" BuildableName="DesktopItemsSampleApp.app" BlueprintName="DesktopItemsMacHost" ReferencedContainer="container:DesktopItemsSampleApp.xcodeproj"/>
    </BuildableProductRunnable>
  </LaunchAction>
</Scheme>
"""


_USED_IDS: set[str] = set()


def make_id(name: str) -> str:
    candidate = hashlib.sha256(name.encode("utf-8")).hexdigest()[:24].upper()
    if candidate not in _USED_IDS:
        _USED_IDS.add(candidate)
        return candidate
    counter = 1
    while True:
        candidate = hashlib.sha256(f"{name}#{counter}".encode("utf-8")).hexdigest()[:24].upper()
        if candidate not in _USED_IDS:
            _USED_IDS.add(candidate)
            return candidate
        counter += 1


def _quote(value: str) -> str:
    if value == "":
        return '""'
    if _SAFE_RE.match(value):
        return value
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def _format_value(value: Any, indent: int = 0) -> str:
    if isinstance(value, dict):
        if not value:
            return "{ }"
        inner = "; ".join(f"{key} = {_format_value(item, indent + 1)}" for key, item in value.items())
        return "{ " + inner + "; }"
    if isinstance(value, (list, tuple)):
        if not value:
            return "()"
        return "(" + ", ".join(_format_value(item, indent) for item in value) + ")"
    if isinstance(value, bool):
        return "1" if value else "0"
    if isinstance(value, int):
        return str(value)
    return _quote(str(value))


def _serialize_project(objects: dict[str, dict[str, Any]], root_object_id: str) -> str:
    lines = ["// !$*UTF8*$!", "{"]
    lines.append("\tarchiveVersion = 1;")
    lines.append("\tclasses = {")
    lines.append("\t};")
    lines.append("\tobjectVersion = 56;")
    lines.append("\tobjects = {")
    for object_id in sorted(objects):
        lines.append(f"\t\t{object_id} = {_format_value(objects[object_id], 2)};")
    lines.append("\t};")
    lines.append(f"\trootObject = {root_object_id};")
    lines.append("}")
    return "\n".join(lines) + "\n"


def _relative_path(path: Path, base: Path) -> str:
    return Path(os.path.relpath(path, base)).as_posix()


def _common_settings() -> dict[str, Any]:
    return {
        "SDKROOT": "macosx",
        "MACOSX_DEPLOYMENT_TARGET": "13.0",
        "SUPPORTED_PLATFORMS": "macosx",
        "SWIFT_VERSION": "5.0",
        "CODE_SIGN_IDENTITY": "-",
        "CODE_SIGNING_ALLOWED": "YES",
        "CODE_SIGNING_REQUIRED": "NO",
        "ENABLE_USER_SCRIPT_SANDBOXING": "NO",
        "ONLY_ACTIVE_ARCH": "YES",
    }


def _app_settings(info_plist_path: Path) -> dict[str, Any]:
    settings = _common_settings()
    settings["PRODUCT_NAME"] = "DesktopItemsSampleApp"
    settings["WRAPPER_EXTENSION"] = "app"
    settings["MACH_O_TYPE"] = "executable"
    settings["PRODUCT_MODULE_NAME"] = "DesktopItemsMacApp"
    settings["PRODUCT_BUNDLE_IDENTIFIER"] = "com.aidmvvm.desktop-items-sample"
    settings["INFOPLIST_FILE"] = str(info_plist_path)
    settings["GENERATE_INFOPLIST_FILE"] = "NO"
    return settings


def _uitests_settings() -> dict[str, Any]:
    settings = _common_settings()
    settings["PRODUCT_NAME"] = "$(TARGET_NAME)"
    settings["PRODUCT_BUNDLE_IDENTIFIER"] = "com.aidmvvm.desktop-items-sample.uitests"
    settings["GENERATE_INFOPLIST_FILE"] = "YES"
    settings["TEST_TARGET_NAME"] = "DesktopItemsMacHost"
    return settings


def _build_configuration(name: str, settings: dict[str, Any]) -> dict[str, Any]:
    build_settings = dict(settings)
    if name == "Debug":
        build_settings["SWIFT_OPTIMIZATION_LEVEL"] = "-Onone"
    return {"isa": "XCBuildConfiguration", "buildSettings": build_settings, "name": name}


def _configuration_list(debug_id: str, release_id: str) -> dict[str, Any]:
    return {
        "isa": "XCConfigurationList",
        "buildConfigurations": [debug_id, release_id],
        "defaultConfigurationIsVisible": 0,
        "defaultConfigurationName": "Release",
    }


def _build_phase(isa: str, files: list[str]) -> dict[str, Any]:
    return {
        "isa": isa,
        "buildActionMask": 2147483647,
        "files": files,
        "runOnlyForDeploymentPostprocessing": 0,
    }


def _file_reference(
    path: str,
    source_tree: str,
    last_known_file_type: str | None = None,
    explicit_file_type: str | None = None,
) -> dict[str, Any]:
    reference: dict[str, Any] = {"isa": "PBXFileReference"}
    if last_known_file_type is not None:
        reference["lastKnownFileType"] = last_known_file_type
    if explicit_file_type is not None:
        reference["explicitFileType"] = explicit_file_type
    reference["path"] = path
    reference["sourceTree"] = source_tree
    return reference


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate the DesktopItemsSampleApp macOS Xcode project.")
    parser.add_argument("--output-dir", default=None, help="Output directory (default: <repo>/.generated/macos).")
    args = parser.parse_args(argv)

    repo_root = Path(__file__).resolve().parent.parent
    if args.output_dir:
        output_dir = Path(args.output_dir).resolve()
    else:
        output_dir = (repo_root / ".generated" / "macos").resolve()
    project_dir = output_dir / "DesktopItemsSampleApp.xcodeproj"
    info_plist_path = output_dir / "Info.plist"

    main_swift = repo_root / "Examples" / "DesktopItemsSampleApp" / "App" / "DesktopItemsSampleAppMain.swift"
    demo_json = repo_root / "fixtures" / "demo" / "demo_tour.json"
    uitests_dir = repo_root / "Examples" / "DesktopItemsSampleApp" / "UITests"

    missing: list[str] = []
    if not main_swift.is_file():
        missing.append(str(main_swift))
    if not demo_json.is_file():
        missing.append(str(demo_json))
    uitest_files: list[Path] = []
    if not uitests_dir.is_dir():
        missing.append(str(uitests_dir))
    else:
        uitest_files = sorted(uitests_dir.glob("*.swift"))
        if not uitest_files:
            missing.append(str(uitests_dir / "*.swift"))
    if missing:
        print(f"error: required source file(s) missing: {', '.join(missing)}", file=sys.stderr)
        return 1

    project_id = make_id("PBXProject:DesktopItemsSampleApp")
    main_group_id = make_id("PBXGroup:main")
    app_group_id = make_id("PBXGroup:Examples/DesktopItemsSampleApp/App")
    uitests_group_id = make_id("PBXGroup:Examples/DesktopItemsSampleApp/UITests")
    fixtures_group_id = make_id("PBXGroup:fixtures/demo")
    product_ref_group_id = make_id("PBXGroup:Products")

    main_swift_rel = main_swift.relative_to(repo_root).as_posix()
    demo_json_rel = demo_json.relative_to(repo_root).as_posix()
    main_swift_ref_id = make_id(f"PBXFileReference:{main_swift_rel}")
    demo_json_ref_id = make_id(f"PBXFileReference:{demo_json_rel}")
    uitest_ref_ids: dict[Path, str] = {
        path: make_id(f"PBXFileReference:{path.relative_to(repo_root).as_posix()}") for path in uitest_files
    }
    app_product_ref_id = make_id("PBXFileReference:DesktopItemsSampleApp.app")
    uitests_product_ref_id = make_id("PBXFileReference:DesktopItemsSampleAppUITests.xctest")

    main_swift_build_id = make_id(f"PBXBuildFile:{main_swift_rel}:DesktopItemsMacHost")
    demo_app_build_id = make_id(f"PBXBuildFile:{demo_json_rel}:DesktopItemsMacHost")
    demo_uitests_build_id = make_id(f"PBXBuildFile:{demo_json_rel}:DesktopItemsSampleAppUITests")
    package_product_build_id = make_id("PBXBuildFile:DesktopItemsSampleApp:packageProduct")
    uitest_build_ids: dict[Path, str] = {
        path: make_id(f"PBXBuildFile:{path.relative_to(repo_root).as_posix()}:DesktopItemsSampleAppUITests")
        for path in uitest_files
    }

    app_sources_id = make_id("PBXSourcesBuildPhase:DesktopItemsMacHost")
    app_frameworks_id = make_id("PBXFrameworksBuildPhase:DesktopItemsMacHost")
    app_resources_id = make_id("PBXResourcesBuildPhase:DesktopItemsMacHost")
    uitests_sources_id = make_id("PBXSourcesBuildPhase:DesktopItemsSampleAppUITests")
    uitests_frameworks_id = make_id("PBXFrameworksBuildPhase:DesktopItemsSampleAppUITests")
    uitests_resources_id = make_id("PBXResourcesBuildPhase:DesktopItemsSampleAppUITests")

    app_target_id = make_id("PBXNativeTarget:DesktopItemsMacHost")
    uitests_target_id = make_id("PBXNativeTarget:DesktopItemsSampleAppUITests")

    package_ref_id = make_id("XCLocalSwiftPackageReference:repoRoot")
    package_product_dep_id = make_id("XCSwiftPackageProductDependency:DesktopItemsMacHost")
    aid_desktop_product_dep_id = make_id("XCSwiftPackageProductDependency:DesktopItemsMacHost:AIDDesktop")
    aid_desktop_product_build_id = make_id("PBXBuildFile:AIDDesktop:packageProduct")
    proxy_id = make_id("PBXContainerItemProxy:DesktopItemsSampleAppUITests")
    target_dep_id = make_id("PBXTargetDependency:DesktopItemsSampleAppUITests")

    project_debug_id = make_id("XCBuildConfiguration:project:Debug")
    project_release_id = make_id("XCBuildConfiguration:project:Release")
    project_config_list_id = make_id("XCConfigurationList:project")
    app_debug_id = make_id("XCBuildConfiguration:DesktopItemsMacHost:Debug")
    app_release_id = make_id("XCBuildConfiguration:DesktopItemsMacHost:Release")
    app_config_list_id = make_id("XCConfigurationList:DesktopItemsMacHost")
    uitests_debug_id = make_id("XCBuildConfiguration:DesktopItemsSampleAppUITests:Debug")
    uitests_release_id = make_id("XCBuildConfiguration:DesktopItemsSampleAppUITests:Release")
    uitests_config_list_id = make_id("XCConfigurationList:DesktopItemsSampleAppUITests")

    objects: dict[str, dict[str, Any]] = {}

    objects[main_swift_ref_id] = _file_reference(
        _relative_path(main_swift, output_dir), "SOURCE_ROOT", last_known_file_type="sourcecode.swift"
    )
    objects[demo_json_ref_id] = _file_reference(
        _relative_path(demo_json, output_dir), "SOURCE_ROOT", last_known_file_type="text.json"
    )
    for path, ref_id in uitest_ref_ids.items():
        objects[ref_id] = _file_reference(
            _relative_path(path, output_dir), "SOURCE_ROOT", last_known_file_type="sourcecode.swift"
        )
    objects[app_product_ref_id] = _file_reference(
        "DesktopItemsSampleApp.app", "BUILT_PRODUCTS_DIR", explicit_file_type="wrapper.application"
    )
    objects[uitests_product_ref_id] = _file_reference(
        "DesktopItemsSampleAppUITests.xctest", "BUILT_PRODUCTS_DIR", explicit_file_type="wrapper.cfbundle"
    )

    objects[main_swift_build_id] = {"isa": "PBXBuildFile", "fileRef": main_swift_ref_id}
    objects[demo_app_build_id] = {"isa": "PBXBuildFile", "fileRef": demo_json_ref_id}
    objects[demo_uitests_build_id] = {"isa": "PBXBuildFile", "fileRef": demo_json_ref_id}
    objects[package_product_build_id] = {"isa": "PBXBuildFile", "productRef": package_product_dep_id}
    objects[aid_desktop_product_build_id] = {"isa": "PBXBuildFile", "productRef": aid_desktop_product_dep_id}
    for path, build_id in uitest_build_ids.items():
        objects[build_id] = {"isa": "PBXBuildFile", "fileRef": uitest_ref_ids[path]}

    objects[main_group_id] = {
        "isa": "PBXGroup",
        "children": [app_group_id, uitests_group_id, fixtures_group_id, product_ref_group_id],
        "sourceTree": "<group>",
    }
    objects[app_group_id] = {"isa": "PBXGroup", "children": [main_swift_ref_id], "sourceTree": "<group>"}
    objects[uitests_group_id] = {
        "isa": "PBXGroup",
        "children": list(uitest_ref_ids.values()),
        "sourceTree": "<group>",
    }
    objects[fixtures_group_id] = {"isa": "PBXGroup", "children": [demo_json_ref_id], "sourceTree": "<group>"}
    objects[product_ref_group_id] = {
        "isa": "PBXGroup",
        "children": [app_product_ref_id, uitests_product_ref_id],
        "name": "Products",
        "sourceTree": "<group>",
    }

    objects[app_sources_id] = _build_phase("PBXSourcesBuildPhase", [main_swift_build_id])
    objects[app_frameworks_id] = _build_phase("PBXFrameworksBuildPhase", [package_product_build_id, aid_desktop_product_build_id])
    objects[app_resources_id] = _build_phase("PBXResourcesBuildPhase", [demo_app_build_id])
    objects[uitests_sources_id] = _build_phase("PBXSourcesBuildPhase", list(uitest_build_ids.values()))
    objects[uitests_frameworks_id] = _build_phase("PBXFrameworksBuildPhase", [])
    objects[uitests_resources_id] = _build_phase("PBXResourcesBuildPhase", [demo_uitests_build_id])

    objects[package_ref_id] = {"isa": "XCLocalSwiftPackageReference", "relativePath": _relative_path(repo_root, output_dir)}
    objects[package_product_dep_id] = {
        "isa": "XCSwiftPackageProductDependency",
        "package": package_ref_id,
        "productName": "DesktopItemsSampleApp",
    }
    objects[aid_desktop_product_dep_id] = {
        "isa": "XCSwiftPackageProductDependency",
        "package": package_ref_id,
        "productName": "AIDDesktop",
    }
    objects[proxy_id] = {
        "isa": "PBXContainerItemProxy",
        "containerPortal": project_id,
        "proxyType": 1,
        "remoteGlobalIDString": app_target_id,
        "remoteInfo": "DesktopItemsMacHost",
    }
    objects[target_dep_id] = {"isa": "PBXTargetDependency", "target": app_target_id, "targetProxy": proxy_id}

    objects[app_target_id] = {
        "isa": "PBXNativeTarget",
        "buildConfigurationList": app_config_list_id,
        "buildPhases": [app_sources_id, app_frameworks_id, app_resources_id],
        "buildRules": (),
        "dependencies": (),
        "name": "DesktopItemsMacHost",
        "packageProductDependencies": [package_product_dep_id, aid_desktop_product_dep_id],
        "productName": "DesktopItemsSampleApp",
        "productReference": app_product_ref_id,
        "productType": "com.apple.product-type.application",
    }
    objects[uitests_target_id] = {
        "isa": "PBXNativeTarget",
        "buildConfigurationList": uitests_config_list_id,
        "buildPhases": [uitests_sources_id, uitests_frameworks_id, uitests_resources_id],
        "buildRules": (),
        "dependencies": [target_dep_id],
        "name": "DesktopItemsSampleAppUITests",
        "packageProductDependencies": (),
        "productName": "DesktopItemsSampleAppUITests",
        "productReference": uitests_product_ref_id,
        "productType": "com.apple.product-type.bundle.ui-testing",
    }

    objects[project_debug_id] = _build_configuration("Debug", _common_settings())
    objects[project_release_id] = _build_configuration("Release", _common_settings())
    objects[project_config_list_id] = _configuration_list(project_debug_id, project_release_id)
    objects[app_debug_id] = _build_configuration("Debug", _app_settings(info_plist_path))
    objects[app_release_id] = _build_configuration("Release", _app_settings(info_plist_path))
    objects[app_config_list_id] = _configuration_list(app_debug_id, app_release_id)
    objects[uitests_debug_id] = _build_configuration("Debug", _uitests_settings())
    objects[uitests_release_id] = _build_configuration("Release", _uitests_settings())
    objects[uitests_config_list_id] = _configuration_list(uitests_debug_id, uitests_release_id)

    objects[project_id] = {
        "isa": "PBXProject",
        "attributes": {
            "BuildIndependentTargetsInParallel": 1,
            "LastSwiftUpdateCheck": 1600,
            "LastUpgradeCheck": 1600,
            "TargetAttributes": {uitests_target_id: {"TestTargetID": app_target_id}},
        },
        "buildConfigurationList": project_config_list_id,
        "compatibilityVersion": "Xcode 14.0",
        "developmentRegion": "en",
        "hasScannedForEncodings": 0,
        "knownRegions": ["en", "Base"],
        "mainGroup": main_group_id,
        "productRefGroup": product_ref_group_id,
        "projectDirPath": "",
        "projectRoot": "",
        "targets": [app_target_id, uitests_target_id],
        "packageReferences": [package_ref_id],
    }

    info_plist: dict[str, Any] = {
        "CFBundleDevelopmentRegion": "en",
        "CFBundleExecutable": "$(EXECUTABLE_NAME)",
        "CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)",
        "CFBundleName": "$(PRODUCT_NAME)",
        "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": "1.0",
        "CFBundleVersion": 1,
        "LSMinimumSystemVersion": "13.0",
        "NSPrincipalClass": "NSApplication",
        "CFBundleURLTypes": [
            {
                "CFBundleURLName": "com.aidmvvm.desktop-items-sample",
                "CFBundleURLSchemes": ["aid"],
            }
        ],
    }

    output_dir.mkdir(parents=True, exist_ok=True)
    project_dir.mkdir(parents=True, exist_ok=True)
    with info_plist_path.open("wb") as handle:
        plistlib.dump(info_plist, handle, sort_keys=True)
    (project_dir / "project.pbxproj").write_text(_serialize_project(objects, project_id), encoding="utf-8")

    scheme_dir = project_dir / "xcshareddata" / "xcschemes"
    scheme_dir.mkdir(parents=True, exist_ok=True)
    scheme = SCHEME_TEMPLATE.replace("APP_TARGET_ID", app_target_id).replace("TEST_TARGET_ID", uitests_target_id)
    (scheme_dir / "DesktopItemsSampleApp.xcscheme").write_text(scheme, encoding="utf-8")

    print(project_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
