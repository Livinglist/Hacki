import SwiftUI

struct StoryWidgetTheme: Decodable {
    let light: Palette
    let dark: Palette

    struct Palette: Decodable {
        let font: String?
        let background: UInt32
        let title: UInt32
        let body: UInt32
        let metadata: UInt32
    }

    static func textFont(for font: String?, size: CGFloat, bold: Bool = false) -> Font {
        let family: String
        switch font {
        case "roboto": return .system(size: size, weight: bold ? .bold : .regular)
        case "ubuntu": family = "Ubuntu"
        case "ubuntuMono": family = "UbuntuMono"
        case "notoSerif": family = "NotoSerif"
        case "exo2": family = "Exo2"
        case "atkinsonHyperlegible": family = "AtkinsonHyperlegible"
        case "courier": family = "Courier"
        // WidgetKit can render before Hacki shares its first theme. Match FontPreference.
        default: family = "RobotoSlab"
        }
        let regular = family == "NotoSerif" || family == "Courier" ? family : family + "-Regular"
        return .custom(bold ? family + "-Bold" : regular, fixedSize: size)
    }

    static func load() -> StoryWidgetTheme? {
        guard let json = UserDefaults(suiteName: "group.com.jiaqi.hacki")?.string(forKey: "storyWidgetTheme")
        else { return nil }
        return try? JSONDecoder().decode(Self.self, from: Data(json.utf8))
    }
}

extension Color {
    init(argb: UInt32) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xff) / 255,
            green: Double((argb >> 8) & 0xff) / 255,
            blue: Double(argb & 0xff) / 255,
            opacity: Double(argb >> 24) / 255
        )
    }
}
