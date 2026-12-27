#!/usr/bin/env python3
"""Generate a clean, deterministic Xcode project (Ironline.xcodeproj)
for the Ironline iOS app and its RestTimerWidget Live Activity extension.

Zero external dependencies — uses only Python's standard library.
"""

from __future__ import annotations

import hashlib
import os
from pathlib import Path
from typing import Dict, List, Tuple

ROOT = Path(__file__).resolve().parent.parent
PROJECT_NAME = "Ironline"
APP_BUNDLE_ID = "com.nkreddy.ironline"
WIDGET_TARGET = "RestTimerWidget"
WIDGET_BUNDLE_ID = f"{APP_BUNDLE_ID}.RestTimerWidget"
UI_TEST_TARGET = "IronlineUITests"
UI_TEST_BUNDLE_ID = f"{APP_BUNDLE_ID}.uitests"
DEPLOYMENT_TARGET = "17.0"
SWIFT_VERSION = "5.0"

XCODEPROJ_DIR = ROOT / f"{PROJECT_NAME}.xcodeproj"
SCHEME_DIR = XCODEPROJ_DIR / "xcshareddata" / "xcschemes"


def pbx_id(key: str) -> str:
    """Deterministic 24-char uppercase hex PBX object ID."""
    return hashlib.sha1(key.encode("utf-8")).hexdigest()[:24].upper()


def q(value: str) -> str:
    """Quote a PBX string if needed."""
    safe = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_./-")
    if value and all(c in safe for c in value):
        return value
    escaped = value.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'


def collect_swift_files(base: Path) -> List[Path]:
    if not base.exists():
        return []
    return sorted(p for p in base.rglob("*.swift") if p.is_file())


def build_group_tree(paths: List[Path], root_rel: Path) -> Dict:
    """Build nested dict tree of directories and files."""
    tree: Dict = {}
    for p in paths:
        rel = p.relative_to(ROOT)
        parts = rel.parts
        node = tree
        for part in parts[:-1]:
            node = node.setdefault(part, {})
        node[parts[-1]] = rel
    return tree


def file_type_for(path: Path) -> str:
    suffix = path.suffix.lower()
    if suffix == ".swift":
        return "sourcecode.swift"
    if suffix == ".plist":
        return "text.plist.xml"
    if suffix == ".entitlements":
        return "text.plist.entitlements"
    if suffix == ".xcassets":
        return "folder.assetcatalog"
    if suffix == ".appex":
        return "wrapper.app-extension"
    if suffix == ".app":
        return "wrapper.application"
    if suffix == ".xctest":
        return "wrapper.cfbundle"
    return "text"


def generate() -> None:
    app_swift = collect_swift_files(ROOT / "Ironline")
    widget_swift = collect_swift_files(ROOT / "RestTimerWidget")
    ui_test_swift = collect_swift_files(ROOT / "IronlineUITests")
    shared_attr = ROOT / "Ironline" / "Core" / "LiveActivity" / "RestTimerAttributes.swift"

    if not app_swift:
        raise RuntimeError("No Swift files found under Ironline/")
    if not widget_swift:
        raise RuntimeError("No Swift files found under RestTimerWidget/")

    app_assets = ROOT / "Ironline" / "Assets.xcassets"
    app_plist = ROOT / "Ironline" / "Info.plist"
    app_entitlements = ROOT / "Ironline" / "Ironline.entitlements"
    widget_plist = ROOT / "RestTimerWidget" / "Info.plist"

    all_file_refs: Dict[str, Tuple[str, str, str]] = {}  # key -> (id, relpath, lastKnownFileType)
    def add_file_ref(rel: Path, explicit_type: str | None = None) -> str:
        rel_str = rel.as_posix()
        fid = pbx_id(f"fileref:{rel_str}")
        ftype = explicit_type or file_type_for(rel)
        all_file_refs[rel_str] = (fid, rel_str, ftype)
        return fid

    app_source_refs = [add_file_ref(p.relative_to(ROOT)) for p in app_swift]
    widget_source_refs = [add_file_ref(p.relative_to(ROOT)) for p in widget_swift]
    ui_test_source_refs = [add_file_ref(p.relative_to(ROOT)) for p in ui_test_swift]
    shared_attr_ref = add_file_ref(shared_attr.relative_to(ROOT))

    assets_ref = add_file_ref(app_assets.relative_to(ROOT), "folder.assetcatalog")
    app_plist_ref = add_file_ref(app_plist.relative_to(ROOT), "text.plist.xml")
    app_ent_ref = add_file_ref(app_entitlements.relative_to(ROOT), "text.plist.entitlements")
    widget_plist_ref = add_file_ref(widget_plist.relative_to(ROOT), "text.plist.xml")

    app_product_id = pbx_id("product:Ironline.app")
    widget_product_id = pbx_id("product:RestTimerWidget.appex")
    ui_test_product_id = pbx_id("product:IronlineUITests.xctest")

    # Build files
    build_files: List[Tuple[str, str, str, str]] = []  # (id, fileRef, label, extraSettings)
    app_sources_bf: List[str] = []
    for p, fid in zip(app_swift, app_source_refs):
        bfid = pbx_id(f"bf:app:{p.relative_to(ROOT).as_posix()}")
        build_files.append((bfid, fid, p.name, ""))
        app_sources_bf.append(bfid)

    app_resources_bf: List[str] = []
    assets_bf = pbx_id("bf:app:Assets.xcassets")
    build_files.append((assets_bf, assets_ref, "Assets.xcassets", ""))
    app_resources_bf.append(assets_bf)

    widget_sources_bf: List[str] = []
    for p, fid in zip(widget_swift, widget_source_refs):
        bfid = pbx_id(f"bf:widget:{p.relative_to(ROOT).as_posix()}")
        build_files.append((bfid, fid, p.name, ""))
        widget_sources_bf.append(bfid)

    shared_attr_widget_bf = pbx_id("bf:widget:RestTimerAttributes.swift")
    build_files.append((shared_attr_widget_bf, shared_attr_ref, "RestTimerAttributes.swift", ""))
    widget_sources_bf.append(shared_attr_widget_bf)

    embed_widget_bf = pbx_id("bf:app:embed:RestTimerWidget.appex")
    build_files.append(
        (embed_widget_bf, widget_product_id, "RestTimerWidget.appex", "settings = {ATTRIBUTES = (RemoveHeadersOnCopy, ); }; ")
    )

    ui_test_sources_bf: List[str] = []
    for p, fid in zip(ui_test_swift, ui_test_source_refs):
        bfid = pbx_id(f"bf:uitest:{p.relative_to(ROOT).as_posix()}")
        build_files.append((bfid, fid, p.name, ""))
        ui_test_sources_bf.append(bfid)

    # Groups
    groups: List[Tuple[str, str, List[str], str]] = []  # (id, name, child_ids, path_attr)

    def emit_tree_group(name: str, node: Dict, prefix: str, dir_path: str) -> str:
        children: List[str] = []
        for key in sorted(node.keys()):
            val = node[key]
            if isinstance(val, dict):
                gid = emit_tree_group(key, val, f"{prefix}/{key}", key)
                children.append(gid)
            else:
                fid = all_file_refs[val.as_posix()][0]
                children.append(fid)
        gid = pbx_id(f"group:{prefix}")
        groups.append((gid, name, children, dir_path))
        return gid

    app_files_for_tree = [p for p in app_swift] + [app_assets, app_plist, app_entitlements]
    widget_files_for_tree = [p for p in widget_swift] + [widget_plist]

    app_tree = build_group_tree(app_files_for_tree, ROOT)["Ironline"]
    widget_tree = build_group_tree(widget_files_for_tree, ROOT)["RestTimerWidget"]

    app_group_id = emit_tree_group("Ironline", app_tree, "Ironline", "Ironline")
    widget_group_id = emit_tree_group("RestTimerWidget", widget_tree, "RestTimerWidget", "RestTimerWidget")

    extra_main_children = [app_group_id, widget_group_id]
    if ui_test_swift:
        ui_test_tree = build_group_tree(ui_test_swift, ROOT)["IronlineUITests"]
        ui_test_group_id = emit_tree_group("IronlineUITests", ui_test_tree, "IronlineUITests", "IronlineUITests")
        extra_main_children.append(ui_test_group_id)

    product_children = [app_product_id, widget_product_id]
    if ui_test_swift:
        product_children.append(ui_test_product_id)

    products_group_id = pbx_id("group:Products")
    groups.append((products_group_id, "Products", product_children, ""))

    main_group_id = pbx_id("group:main")
    extra_main_children.append(products_group_id)
    groups.append((main_group_id, "", extra_main_children, ""))

    # Build phases
    app_sources_phase = pbx_id("phase:app:sources")
    app_frameworks_phase = pbx_id("phase:app:frameworks")
    app_resources_phase = pbx_id("phase:app:resources")
    app_embed_ext_phase = pbx_id("phase:app:embed_extensions")

    widget_sources_phase = pbx_id("phase:widget:sources")
    widget_frameworks_phase = pbx_id("phase:widget:frameworks")
    widget_resources_phase = pbx_id("phase:widget:resources")

    ui_test_sources_phase = pbx_id("phase:uitest:sources")
    ui_test_frameworks_phase = pbx_id("phase:uitest:frameworks")
    ui_test_resources_phase = pbx_id("phase:uitest:resources")

    # Targets & Dependency
    project_id = pbx_id("project:Ironline")
    app_target_id = pbx_id("target:Ironline")
    widget_target_id = pbx_id("target:RestTimerWidget")
    ui_test_target_id = pbx_id("target:IronlineUITests")
    container_proxy_id = pbx_id("proxy:RestTimerWidget")
    target_dep_id = pbx_id("dep:app->widget")
    ui_test_proxy_id = pbx_id("proxy:uitest->app")
    ui_test_dep_id = pbx_id("dep:uitest->app")

    # Build configs
    proj_cfg_debug = pbx_id("cfg:proj:Debug")
    proj_cfg_release = pbx_id("cfg:proj:Release")
    proj_cfg_list = pbx_id("cfglist:proj")

    app_cfg_debug = pbx_id("cfg:app:Debug")
    app_cfg_release = pbx_id("cfg:app:Release")
    app_cfg_list = pbx_id("cfglist:app")

    widget_cfg_debug = pbx_id("cfg:widget:Debug")
    widget_cfg_release = pbx_id("cfg:widget:Release")
    widget_cfg_list = pbx_id("cfglist:widget")

    ui_test_cfg_debug = pbx_id("cfg:uitest:Debug")
    ui_test_cfg_release = pbx_id("cfg:uitest:Release")
    ui_test_cfg_list = pbx_id("cfglist:uitest")

    lines: List[str] = []
    a = lines.append
    a("// !$*UTF8*$!")
    a("{")
    a("\tarchiveVersion = 1;")
    a("\tclasses = {")
    a("\t};")
    a("\tobjectVersion = 56;")
    a("\tobjects = {")
    a("")

    a("/* Begin PBXBuildFile section */")
    for bfid, fid, label, extra in build_files:
        a(f"\t\t{bfid} /* {label} */ = {{isa = PBXBuildFile; fileRef = {fid} /* {label} */; {extra}}};")
    a("/* End PBXBuildFile section */")
    a("")

    a("/* Begin PBXContainerItemProxy section */")
    a(f"\t\t{container_proxy_id} /* PBXContainerItemProxy */ = {{")
    a("\t\t\tisa = PBXContainerItemProxy;")
    a(f"\t\t\tcontainerPortal = {project_id} /* Project object */;")
    a("\t\t\tproxyType = 1;")
    a(f"\t\t\tremoteGlobalIDString = {widget_target_id};")
    a(f"\t\t\tremoteInfo = {WIDGET_TARGET};")
    a("\t\t};")
    if ui_test_swift:
        a(f"\t\t{ui_test_proxy_id} /* PBXContainerItemProxy */ = {{")
        a("\t\t\tisa = PBXContainerItemProxy;")
        a(f"\t\t\tcontainerPortal = {project_id} /* Project object */;")
        a("\t\t\tproxyType = 1;")
        a(f"\t\t\tremoteGlobalIDString = {app_target_id};")
        a(f"\t\t\tremoteInfo = {PROJECT_NAME};")
        a("\t\t};")
    a("/* End PBXContainerItemProxy section */")
    a("")

    a("/* Begin PBXCopyFilesBuildPhase section */")
    a(f"\t\t{app_embed_ext_phase} /* Embed Foundation Extensions */ = {{")
    a("\t\t\tisa = PBXCopyFilesBuildPhase;")
    a("\t\t\tbuildActionMask = 2147483647;")
    a('\t\t\tdstPath = "";')
    a("\t\t\tdstSubfolderSpec = 13;")
    a("\t\t\tfiles = (")
    a(f"\t\t\t\t{embed_widget_bf} /* RestTimerWidget.appex in Embed Foundation Extensions */,")
    a("\t\t\t);")
    a('\t\t\tname = "Embed Foundation Extensions";')
    a("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    a("\t\t};")
    a("/* End PBXCopyFilesBuildPhase section */")
    a("")

    a("/* Begin PBXFileReference section */")
    for rel_str in sorted(all_file_refs.keys()):
        fid, _, ftype = all_file_refs[rel_str]
        name = Path(rel_str).name
        a(
            f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; '
            f'path = {q(name)}; sourceTree = "<group>"; }};'
        )
    a(
        f'\t\t{app_product_id} /* Ironline.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; '
        f'includeInIndex = 0; path = Ironline.app; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    a(
        f'\t\t{widget_product_id} /* RestTimerWidget.appex */ = {{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; '
        f'includeInIndex = 0; path = RestTimerWidget.appex; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    if ui_test_swift:
        a(
            f'\t\t{ui_test_product_id} /* IronlineUITests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; '
            f'includeInIndex = 0; path = IronlineUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};'
        )
    a("/* End PBXFileReference section */")
    a("")

    a("/* Begin PBXFrameworksBuildPhase section */")
    fw_phases = [(app_frameworks_phase, "Ironline"), (widget_frameworks_phase, "RestTimerWidget")]
    if ui_test_swift:
        fw_phases.append((ui_test_frameworks_phase, "IronlineUITests"))
    for pid, label in fw_phases:
        a(f"\t\t{pid} /* Frameworks ({label}) */ = {{")
        a("\t\t\tisa = PBXFrameworksBuildPhase;")
        a("\t\t\tbuildActionMask = 2147483647;")
        a("\t\t\tfiles = (")
        a("\t\t\t);")
        a("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        a("\t\t};")
    a("/* End PBXFrameworksBuildPhase section */")
    a("")

    a("/* Begin PBXGroup section */")
    for gid, name, children, path_attr in groups:
        a(f"\t\t{gid} /* {name or 'main'} */ = {{")
        a("\t\t\tisa = PBXGroup;")
        a("\t\t\tchildren = (")
        for c in children:
            a(f"\t\t\t\t{c},")
        a("\t\t\t);")
        if path_attr:
            a(f"\t\t\tpath = {q(path_attr)};")
        elif name and name != "main":
            a(f"\t\t\tname = {q(name)};")
        a('\t\t\tsourceTree = "<group>";')
        a("\t\t};")
    a("/* End PBXGroup section */")
    a("")

    a("/* Begin PBXNativeTarget section */")
    a(f"\t\t{app_target_id} /* {PROJECT_NAME} */ = {{")
    a("\t\t\tisa = PBXNativeTarget;")
    a(f"\t\t\tbuildConfigurationList = {app_cfg_list} /* Build configuration list for PBXNativeTarget \"{PROJECT_NAME}\" */;")
    a("\t\t\tbuildPhases = (")
    a(f"\t\t\t\t{app_sources_phase} /* Sources */,")
    a(f"\t\t\t\t{app_frameworks_phase} /* Frameworks */,")
    a(f"\t\t\t\t{app_resources_phase} /* Resources */,")
    a(f"\t\t\t\t{app_embed_ext_phase} /* Embed Foundation Extensions */,")
    a("\t\t\t);")
    a("\t\t\tbuildRules = (")
    a("\t\t\t);")
    a("\t\t\tdependencies = (")
    a(f"\t\t\t\t{target_dep_id} /* PBXTargetDependency */,")
    a("\t\t\t);")
    a(f"\t\t\tname = {PROJECT_NAME};")
    a(f"\t\t\tproductName = {PROJECT_NAME};")
    a(f"\t\t\tproductReference = {app_product_id} /* Ironline.app */;")
    a('\t\t\tproductType = "com.apple.product-type.application";')
    a("\t\t};")

    a(f"\t\t{widget_target_id} /* {WIDGET_TARGET} */ = {{")
    a("\t\t\tisa = PBXNativeTarget;")
    a(f"\t\t\tbuildConfigurationList = {widget_cfg_list} /* Build configuration list for PBXNativeTarget \"{WIDGET_TARGET}\" */;")
    a("\t\t\tbuildPhases = (")
    a(f"\t\t\t\t{widget_sources_phase} /* Sources */,")
    a(f"\t\t\t\t{widget_frameworks_phase} /* Frameworks */,")
    a(f"\t\t\t\t{widget_resources_phase} /* Resources */,")
    a("\t\t\t);")
    a("\t\t\tbuildRules = (")
    a("\t\t\t);")
    a("\t\t\tdependencies = (")
    a("\t\t\t);")
    a(f"\t\t\tname = {WIDGET_TARGET};")
    a(f"\t\t\tproductName = {WIDGET_TARGET};")
    a(f"\t\t\tproductReference = {widget_product_id} /* RestTimerWidget.appex */;")
    a('\t\t\tproductType = "com.apple.product-type.app-extension";')
    a("\t\t};")
    if ui_test_swift:
        a(f"\t\t{ui_test_target_id} /* {UI_TEST_TARGET} */ = {{")
        a("\t\t\tisa = PBXNativeTarget;")
        a(f"\t\t\tbuildConfigurationList = {ui_test_cfg_list} /* Build configuration list for PBXNativeTarget \"{UI_TEST_TARGET}\" */;")
        a("\t\t\tbuildPhases = (")
        a(f"\t\t\t\t{ui_test_sources_phase} /* Sources */,")
        a(f"\t\t\t\t{ui_test_frameworks_phase} /* Frameworks */,")
        a(f"\t\t\t\t{ui_test_resources_phase} /* Resources */,")
        a("\t\t\t);")
        a("\t\t\tbuildRules = (")
        a("\t\t\t);")
        a("\t\t\tdependencies = (")
        a(f"\t\t\t\t{ui_test_dep_id} /* PBXTargetDependency */,")
        a("\t\t\t);")
        a(f"\t\t\tname = {UI_TEST_TARGET};")
        a(f"\t\t\tproductName = {UI_TEST_TARGET};")
        a(f"\t\t\tproductReference = {ui_test_product_id} /* IronlineUITests.xctest */;")
        a('\t\t\tproductType = "com.apple.product-type.bundle.ui-testing";')
        a("\t\t};")
    a("/* End PBXNativeTarget section */")
    a("")

    a("/* Begin PBXProject section */")
    a(f"\t\t{project_id} /* Project object */ = {{")
    a("\t\t\tisa = PBXProject;")
    a("\t\t\tattributes = {")
    a("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
    a("\t\t\t\tLastSwiftUpdateCheck = 1620;")
    a("\t\t\t\tLastUpgradeCheck = 1620;")
    a("\t\t\t\tTargetAttributes = {")
    a(f"\t\t\t\t\t{app_target_id} = {{")
    a("\t\t\t\t\t\tCreatedOnToolsVersion = 16.2;")
    a("\t\t\t\t\t\tProvisioningStyle = Automatic;")
    a("\t\t\t\t\t};")
    a(f"\t\t\t\t\t{widget_target_id} = {{")
    a("\t\t\t\t\t\tCreatedOnToolsVersion = 16.2;")
    a("\t\t\t\t\t\tProvisioningStyle = Automatic;")
    a("\t\t\t\t\t};")
    if ui_test_swift:
        a(f"\t\t\t\t\t{ui_test_target_id} = {{")
        a("\t\t\t\t\t\tCreatedOnToolsVersion = 27.3;")
        a(f"\t\t\t\t\t\tTestTargetID = {app_target_id};")
        a("\t\t\t\t\t};")
    a("\t\t\t\t};")
    a("\t\t\t};")
    a(f"\t\t\tbuildConfigurationList = {proj_cfg_list} /* Build configuration list for PBXProject \"{PROJECT_NAME}\" */;")
    a('\t\t\tcompatibilityVersion = "Xcode 14.0";')
    a("\t\t\tdevelopmentRegion = en;")
    a("\t\t\thasScannedForEncodings = 0;")
    a("\t\t\tknownRegions = (")
    a("\t\t\t\ten,")
    a("\t\t\t\tBase,")
    a("\t\t\t);")
    a(f"\t\t\tmainGroup = {main_group_id};")
    a(f"\t\t\tproductRefGroup = {products_group_id} /* Products */;")
    a('\t\t\tprojectDirPath = "";')
    a('\t\t\tprojectRoot = "";')
    a("\t\t\ttargets = (")
    a(f"\t\t\t\t{app_target_id} /* {PROJECT_NAME} */,")
    a(f"\t\t\t\t{widget_target_id} /* {WIDGET_TARGET} */,")
    if ui_test_swift:
        a(f"\t\t\t\t{ui_test_target_id} /* {UI_TEST_TARGET} */,")
    a("\t\t\t);")
    a("\t\t};")
    a("/* End PBXProject section */")
    a("")

    a("/* Begin PBXResourcesBuildPhase section */")
    a(f"\t\t{app_resources_phase} /* Resources */ = {{")
    a("\t\t\tisa = PBXResourcesBuildPhase;")
    a("\t\t\tbuildActionMask = 2147483647;")
    a("\t\t\tfiles = (")
    for bf in app_resources_bf:
        a(f"\t\t\t\t{bf},")
    a("\t\t\t);")
    a("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    a("\t\t};")
    a(f"\t\t{widget_resources_phase} /* Resources */ = {{")
    a("\t\t\tisa = PBXResourcesBuildPhase;")
    a("\t\t\tbuildActionMask = 2147483647;")
    a("\t\t\tfiles = (")
    a("\t\t\t);")
    a("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    a("\t\t};")
    if ui_test_swift:
        a(f"\t\t{ui_test_resources_phase} /* Resources */ = {{")
        a("\t\t\tisa = PBXResourcesBuildPhase;")
        a("\t\t\tbuildActionMask = 2147483647;")
        a("\t\t\tfiles = (")
        a("\t\t\t);")
        a("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        a("\t\t};")
    a("/* End PBXResourcesBuildPhase section */")
    a("")

    a("/* Begin PBXSourcesBuildPhase section */")
    a(f"\t\t{app_sources_phase} /* Sources */ = {{")
    a("\t\t\tisa = PBXSourcesBuildPhase;")
    a("\t\t\tbuildActionMask = 2147483647;")
    a("\t\t\tfiles = (")
    for bf in app_sources_bf:
        a(f"\t\t\t\t{bf},")
    a("\t\t\t);")
    a("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    a("\t\t};")
    a(f"\t\t{widget_sources_phase} /* Sources */ = {{")
    a("\t\t\tisa = PBXSourcesBuildPhase;")
    a("\t\t\tbuildActionMask = 2147483647;")
    a("\t\t\tfiles = (")
    for bf in widget_sources_bf:
        a(f"\t\t\t\t{bf},")
    a("\t\t\t);")
    a("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    a("\t\t};")
    if ui_test_swift:
        a(f"\t\t{ui_test_sources_phase} /* Sources */ = {{")
        a("\t\t\tisa = PBXSourcesBuildPhase;")
        a("\t\t\tbuildActionMask = 2147483647;")
        a("\t\t\tfiles = (")
        for bf in ui_test_sources_bf:
            a(f"\t\t\t\t{bf},")
        a("\t\t\t);")
        a("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
        a("\t\t};")
    a("/* End PBXSourcesBuildPhase section */")
    a("")

    a("/* Begin PBXTargetDependency section */")
    a(f"\t\t{target_dep_id} /* PBXTargetDependency */ = {{")
    a("\t\t\tisa = PBXTargetDependency;")
    a(f"\t\t\ttarget = {widget_target_id} /* {WIDGET_TARGET} */;")
    a(f"\t\t\ttargetProxy = {container_proxy_id} /* PBXContainerItemProxy */;")
    a("\t\t};")
    if ui_test_swift:
        a(f"\t\t{ui_test_dep_id} /* PBXTargetDependency */ = {{")
        a("\t\t\tisa = PBXTargetDependency;")
        a(f"\t\t\ttarget = {app_target_id} /* {PROJECT_NAME} */;")
        a(f"\t\t\ttargetProxy = {ui_test_proxy_id} /* PBXContainerItemProxy */;")
        a("\t\t};")
    a("/* End PBXTargetDependency section */")
    a("")

    a("/* Begin XCBuildConfiguration section */")
    for cfg_id, name, extra in [
        (proj_cfg_debug, "Debug", {
            "DEBUG_INFORMATION_FORMAT": "dwarf",
            "ENABLE_TESTABILITY": "YES",
            "GCC_OPTIMIZATION_LEVEL": "0",
            "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
            "ONLY_ACTIVE_ARCH": "YES",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS": '"DEBUG $(inherited)"',
            "SWIFT_OPTIMIZATION_LEVEL": '"-Onone"',
        }),
        (proj_cfg_release, "Release", {
            "DEBUG_INFORMATION_FORMAT": '"dwarf-with-dsym"',
            "ENABLE_NS_ASSERTIONS": "NO",
            "MTL_ENABLE_DEBUG_INFO": "NO",
            "SWIFT_COMPILATION_MODE": "wholemodule",
            "VALIDATE_PRODUCT": "YES",
        }),
    ]:
        a(f"\t\t{cfg_id} /* {name} */ = {{")
        a("\t\t\tisa = XCBuildConfiguration;")
        a("\t\t\tbuildSettings = {")
        a("\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;")
        a("\t\t\t\tCLANG_ENABLE_MODULES = YES;")
        a("\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;")
        a("\t\t\t\tCODE_SIGN_STYLE = Automatic;")
        a("\t\t\t\tCOPY_PHASE_STRIP = NO;")
        for k, v in sorted(extra.items()):
            a(f"\t\t\t\t{k} = {v};")
        a(f"\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = {DEPLOYMENT_TARGET};")
        a("\t\t\t\tSDKROOT = iphoneos;")
        a(f"\t\t\t\tSWIFT_VERSION = {SWIFT_VERSION};")
        a("\t\t\t};")
        a(f"\t\t\tname = {name};")
        a("\t\t};")

    for cfg_id, name in [(app_cfg_debug, "Debug"), (app_cfg_release, "Release")]:
        a(f"\t\t{cfg_id} /* {name} */ = {{")
        a("\t\t\tisa = XCBuildConfiguration;")
        a("\t\t\tbuildSettings = {")
        a("\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;")
        a("\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;")
        a("\t\t\t\tCODE_SIGN_ENTITLEMENTS = Ironline/Ironline.entitlements;")
        a("\t\t\t\tCODE_SIGN_STYLE = Automatic;")
        a("\t\t\t\tCURRENT_PROJECT_VERSION = 2;")
        a("\t\t\t\tGENERATE_INFOPLIST_FILE = NO;")
        a("\t\t\t\tINFOPLIST_FILE = Ironline/Info.plist;")
        a(f"\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = {DEPLOYMENT_TARGET};")
        a('\t\t\t\tLD_RUNPATH_SEARCH_PATHS = ("$(inherited)", "@executable_path/Frameworks",);')
        a("\t\t\t\tMARKETING_VERSION = 2.0.0;")
        a(f"\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {APP_BUNDLE_ID};")
        a('\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";')
        a("\t\t\t\tSUPPORTS_MACCATALYST = NO;")
        a('\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;')
        a(f"\t\t\t\tSWIFT_VERSION = {SWIFT_VERSION};")
        a('\t\t\t\tTARGETED_DEVICE_FAMILY = "1";')
        a("\t\t\t};")
        a(f"\t\t\tname = {name};")
        a("\t\t};")

    for cfg_id, name in [(widget_cfg_debug, "Debug"), (widget_cfg_release, "Release")]:
        a(f"\t\t{cfg_id} /* {name} */ = {{")
        a("\t\t\tisa = XCBuildConfiguration;")
        a("\t\t\tbuildSettings = {")
        a("\t\t\t\tCODE_SIGN_STYLE = Automatic;")
        a("\t\t\t\tCURRENT_PROJECT_VERSION = 2;")
        a("\t\t\t\tGENERATE_INFOPLIST_FILE = NO;")
        a("\t\t\t\tINFOPLIST_FILE = RestTimerWidget/Info.plist;")
        a(f"\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = {DEPLOYMENT_TARGET};")
        a('\t\t\t\tLD_RUNPATH_SEARCH_PATHS = ("$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks",);')
        a("\t\t\t\tMARKETING_VERSION = 2.0.0;")
        a(f"\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {WIDGET_BUNDLE_ID};")
        a('\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";')
        a("\t\t\t\tSKIP_INSTALL = YES;")
        a(f"\t\t\t\tSWIFT_VERSION = {SWIFT_VERSION};")
        a('\t\t\t\tTARGETED_DEVICE_FAMILY = "1";')
        a("\t\t\t};")
        a(f"\t\t\tname = {name};")
        a("\t\t};")
    if ui_test_swift:
        for cfg_id, name in [(ui_test_cfg_debug, "Debug"), (ui_test_cfg_release, "Release")]:
            a(f"\t\t{cfg_id} /* {name} */ = {{")
            a("\t\t\tisa = XCBuildConfiguration;")
            a("\t\t\tbuildSettings = {")
            a("\t\t\t\tCODE_SIGN_STYLE = Automatic;")
            a("\t\t\t\tCURRENT_PROJECT_VERSION = 2;")
            a("\t\t\t\tGENERATE_INFOPLIST_FILE = YES;")
            a(f"\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = {DEPLOYMENT_TARGET};")
            a("\t\t\t\tMARKETING_VERSION = 2.0.0;")
            a(f"\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {UI_TEST_BUNDLE_ID};")
            a('\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";')
            a(f"\t\t\t\tSWIFT_VERSION = {SWIFT_VERSION};")
            a('\t\t\t\tTARGETED_DEVICE_FAMILY = "1";')
            a(f"\t\t\t\tTEST_TARGET_NAME = {PROJECT_NAME};")
            a("\t\t\t};")
            a(f"\t\t\tname = {name};")
            a("\t\t};")
    a("/* End XCBuildConfiguration section */")
    a("")

    a("/* Begin XCConfigurationList section */")
    cfg_lists = [
        (proj_cfg_list, 'PBXProject "Ironline"', proj_cfg_debug, proj_cfg_release),
        (app_cfg_list, 'PBXNativeTarget "Ironline"', app_cfg_debug, app_cfg_release),
        (widget_cfg_list, 'PBXNativeTarget "RestTimerWidget"', widget_cfg_debug, widget_cfg_release),
    ]
    if ui_test_swift:
        cfg_lists.append((ui_test_cfg_list, 'PBXNativeTarget "IronlineUITests"', ui_test_cfg_debug, ui_test_cfg_release))
    for cl_id, label, d_id, r_id in cfg_lists:
        a(f"\t\t{cl_id} /* Build configuration list for {label} */ = {{")
        a("\t\t\tisa = XCConfigurationList;")
        a("\t\t\tbuildConfigurations = (")
        a(f"\t\t\t\t{d_id} /* Debug */,")
        a(f"\t\t\t\t{r_id} /* Release */,")
        a("\t\t\t);")
        a("\t\t\tdefaultConfigurationIsVisible = 0;")
        a("\t\t\tdefaultConfigurationName = Release;")
        a("\t\t};")
    a("/* End XCConfigurationList section */")
    a("\t};")
    a(f"\trootObject = {project_id} /* Project object */;")
    a("}")

    XCODEPROJ_DIR.mkdir(parents=True, exist_ok=True)
    SCHEME_DIR.mkdir(parents=True, exist_ok=True)

    pbxproj_path = XCODEPROJ_DIR / "project.pbxproj"
    pbxproj_path.write_text("\n".join(lines) + "\n", encoding="utf-8")

    scheme_xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1620"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{app_target_id}"
               BuildableName = "Ironline.app"
               BlueprintName = "Ironline"
               ReferencedContainer = "container:Ironline.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference
            skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{ui_test_target_id}"
               BuildableName = "IronlineUITests.xctest"
               BlueprintName = "IronlineUITests"
               ReferencedContainer = "container:Ironline.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_target_id}"
            BuildableName = "Ironline.app"
            BlueprintName = "Ironline"
            ReferencedContainer = "container:Ironline.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_target_id}"
            BuildableName = "Ironline.app"
            BlueprintName = "Ironline"
            ReferencedContainer = "container:Ironline.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
    (SCHEME_DIR / f"{PROJECT_NAME}.xcscheme").write_text(scheme_xml, encoding="utf-8")

    print(f"Generated {pbxproj_path.relative_to(ROOT)} with {len(app_swift)} app Swift files and {len(widget_swift)} widget Swift files.")


if __name__ == "__main__":
    generate()
