"""Check the packaged binaries and metadata after Xcode has applied target defaults."""
import plistlib
import sys
from zipfile import ZipFile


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
            if b"group.dev.personal.discordpeek.shared" not in executable:
                raise ValueError(f"Missing shared container identifier in {path}")
            if archive.getinfo(path + "_CodeSignature/CodeResources").file_size == 0:
                raise ValueError(f"Missing signing resources in {path}")
            return info

        main = bundle(app)
        extension = bundle(widget)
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
