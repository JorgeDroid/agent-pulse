import Foundation
import CoreText

/// Registers TTF/OTF font files bundled under `Resources/` with the process
/// font manager so `Font.custom("Inter", …)` and `Font.custom("JetBrains Mono", …)`
/// resolve to the bundled variable fonts instead of falling back to system fonts.
enum FontRegistrar {
    static func registerBundledFonts() {
        guard let resources = Bundle.main.resourceURL,
              let enumerator = FileManager.default.enumerator(at: resources, includingPropertiesForKeys: nil)
        else {
            PulseLogger.warning("FontRegistrar: no resource URL", category: .ui)
            return
        }

        var registered = 0
        for case let url as URL in enumerator where ["ttf", "otf"].contains(url.pathExtension.lowercased()) {
            var err: Unmanaged<CFError>?
            if CTFontManagerRegisterFontsForURL(url as CFURL, .process, &err) {
                registered += 1
                PulseLogger.debug("Registered font: \(url.lastPathComponent)", category: .ui)
            } else {
                PulseLogger.warning("Font register failed: \(url.lastPathComponent) — \(String(describing: err?.takeRetainedValue()))", category: .ui)
            }
        }
        PulseLogger.info("Registered \(registered) bundled font file(s)", category: .ui)
    }
}
