"""Check the packaged binaries and metadata after Xcode has applied target defaults."""
import json
import plistlib
import sys
from zipfile import ZipFile


def check_group(executable, path):
    # Read the embedded XML entitlements blob in the signed executable, not
    # codesign's presentation output, which varies between macOS releases.
    magic = bytes.fromhex("fade7171")
    offset = executable.rfind(magic)
    while offset >= 0:
        size = int.from_bytes(executable[offset + 4:offset + 8], "big")
        if 8 < size <= len(executable) - offset:
            blob = executable[offset + 8:offset + size].rstrip(b"\0")
            if blob.startswith((b"<?xml", b"<plist")):
                props = plistlib.loads(blob, fmt=plistlib.FMT_XML)
                if props.get("com.apple.security.application-groups") == ["group.dev.personal.discordpeek.shared"]:
                    return
        offset = executable.rfind(magic, 0, offset)
    raise ValueError(f"Missing CordPeek App Group entitlement in {path}")


def check(ipa):
    app = "Payload/CordPeek.app/"
    widget = app + "PlugIns/PeekWidget.appex/"
    with ZipFile(ipa) as archive:
        def bundle(path):
            info = plistlib.loads(archive.read(path + "Info.plist"))
            family = info.get("UIDeviceFamily")
            if family != [1]:
                raise ValueError(f"{path} must target iPhone only, got {family}")
            if info["CFBundleSupportedPlatforms"] != ["iPhoneOS"]:
                raise ValueError(f"{path} is not a device build")
            for name in [info["CFBundleExecutable"], "Assets.car",
                         "ja.lproj/Localizable.strings", "en.lproj/Localizable.strings"]:
                if archive.getinfo(path + name).file_size == 0:
                    raise ValueError(f"Empty file {path + name}")
            executable = archive.read(path + info["CFBundleExecutable"])
            check_group(executable, path)
            if archive.getinfo(path + "_CodeSignature/CodeResources").file_size == 0:
                raise ValueError(f"Missing signing resources in {path}")
            return info

        main = bundle(app)
        extension = bundle(widget)
        # Shortcuts must discover the action in the host even if no widget is on screen.
        actions = json.loads(archive.read(app + "Metadata.appintents/extract.actionsdata"))["actions"]
        refresh = actions.get("RefreshWidgetsIntent", {})
        if not refresh.get("isDiscoverable") or refresh.get("openAppWhenRun") is not False:
            raise ValueError("Expected a background refresh action available in Shortcuts")
        widget_actions = json.loads(archive.read(widget + "Metadata.appintents/extract.actionsdata"))["actions"]
        activity = {p["name"]: p for p in widget_actions["Personal"]["parameters"]}
        for key in ("favoritePosition", "member", "shuffle", "position"):
            if key not in activity:
                raise ValueError(f"Missing Activity widget option {key}")
        button = widget_actions.get("RefreshWidgetsIntent", {})
        if button.get("openAppWhenRun") is not False or button.get("parameters") or "RefreshCordPeek" in widget_actions:
            raise ValueError("Expected the shared refresh action without a widget-kind selector")
        title = refresh["title"]["key"]
        for lang in ("ja", "en"):
            strings = plistlib.loads(archive.read(app + lang + ".lproj/Localizable.strings"))
            widget_strings = plistlib.loads(archive.read(widget + lang + ".lproj/Localizable.strings"))
            if not widget_strings.get(activity["favoritePosition"]["title"]["key"]):
                raise ValueError(f"Missing {lang} favorite position label")
            if not strings.get(title):
                raise ValueError(f"Missing {lang} Shortcuts action title")
        if not extension["CFBundleIdentifier"].startswith(main["CFBundleIdentifier"] + "."):
            raise ValueError("The widget must use the host bundle ID prefix")
        if extension["NSExtension"]["NSExtensionPointIdentifier"] != "com.apple.widgetkit-extension":
            raise ValueError("Expected a WidgetKit extension")
        for key in ["CFBundleShortVersionString", "CFBundleVersion", "MinimumOSVersion"]:
            if main[key] != extension[key]:
                raise ValueError(f"Host and widget disagree on {key}")
        print(f"Verified {main['CFBundleDisplayName']} build {main['CFBundleVersion']} and WidgetKit for iPhone")


if __name__ == "__main__":
    check(sys.argv[1])
