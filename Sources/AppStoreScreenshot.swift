#if DEBUG && APP_STORE_SCREENSHOTS
import UIKit

enum AppStoreScreenshot: String {
    case switching, cues, audio, disconnected, fullScreen = "full-screen", servers

    static let current = ProcessInfo.processInfo.environment["INCOMPANION_SCREENSHOT_SCENE"]
        .flatMap(AppStoreScreenshot.init(rawValue:))

    var serverName: String {
        switch self {
        case .cues: "Event Control"
        case .audio: "Audio Control"
        default: "Studio A"
        }
    }

    static let columns = 8
    static let rows = 4

    private var keys: [(label: String, symbol: String)] {
        switch self {
        case .switching, .fullScreen, .servers:
            [
                ("CAM 1", "video.fill"), ("CAM 2", "video.fill"), ("CAM 3", "video.fill"), ("CAM 4", "video.fill"),
                ("MEDIA", "play.rectangle"), ("SLIDES", "rectangle.on.rectangle"), ("REMOTE", "globe"), ("BLACK", "circle.lefthalf.filled"),
                ("PREVIEW", "eye"), ("PROGRAM", "dot.radiowaves.left.and.right"), ("CUT", "scissors"), ("AUTO", "arrow.left.arrow.right"),
                ("FADE", "circle.dotted"), ("WIPE", "rectangle.split.2x1"), ("MIX", "square.on.square"), ("FTB", "moon.fill"),
                ("AUDIO", "waveform"), ("GRAPHICS", "rectangle.on.rectangle"), ("LOWER 3RD", "rectangle.bottomthird.inset.filled"), ("LOGO", "seal"),
                ("KEY 1", "key.fill"), ("KEY 2", "key.fill"), ("DSK 1", "square.dashed"), ("DSK 2", "square.dashed"),
                ("RECORD", "record.circle"), ("STREAM", "antenna.radiowaves.left.and.right"), ("REPLAY", "arrow.counterclockwise"), ("CUES", "list.bullet"),
                ("TALLY", "lightbulb"), ("COMMS", "headphones"), ("MONITOR", "display"), ("HOME", "house")
            ]
        case .cues:
            [
                ("STANDBY", "clock"), ("INTRO", "play.circle"), ("WALK IN", "figure.walk"), ("GO LIVE", "antenna.radiowaves.left.and.right"),
                ("HOLD", "pause.fill"), ("RESUME", "play.fill"), ("OUTRO", "stop.fill"), ("RESET", "arrow.counterclockwise"),
                ("PREVIOUS", "backward.end.fill"), ("NEXT", "forward.end.fill"), ("TAKE", "play.fill"), ("REPLAY", "arrow.counterclockwise"),
                ("CUE 1", "1.circle"), ("CUE 2", "2.circle"), ("CUE 3", "3.circle"), ("CUE 4", "4.circle"),
                ("SLIDES", "rectangle.stack"), ("PLAYBACK", "play.rectangle"), ("LOWER 3RD", "rectangle.bottomthird.inset.filled"), ("LOGO", "seal"),
                ("TIMER", "timer"), ("CLOCK", "clock"), ("PROMPT", "text.bubble"), ("NOTES", "list.bullet"),
                ("HOUSE", "lightbulb"), ("LIGHTS", "sun.max"), ("WALKOUT", "figure.walk"), ("MUSIC", "music.note"),
                ("TALKBACK", "mic.fill"), ("PAGER", "bell"), ("MONITOR", "display"), ("HOME", "house")
            ]
        case .audio:
            [
                ("HOST", "mic.fill"), ("GUEST 1", "mic.fill"), ("GUEST 2", "mic.fill"), ("GUEST 3", "mic.fill"),
                ("PLAYBACK", "play.rectangle"), ("MUSIC", "music.note"), ("REMOTE", "globe"), ("AMBIENCE", "mic.fill"),
                ("MUTE 1", "mic.slash"), ("MUTE 2", "mic.slash"), ("MUTE 3", "mic.slash"), ("MUTE 4", "mic.slash"),
                ("SOLO 1", "headphones"), ("SOLO 2", "headphones"), ("SOLO 3", "headphones"), ("SOLO 4", "headphones"),
                ("TALKBACK", "waveform"), ("AUX 1", "slider.vertical.3"), ("AUX 2", "slider.vertical.3"), ("AUX 3", "slider.vertical.3"),
                ("MONITOR", "headphones"), ("DIM", "speaker.wave.1"), ("PFL", "ear"), ("CLEAR", "xmark.circle"),
                ("MASTER", "speaker.wave.3"), ("LEVEL UP", "plus.circle"), ("LEVEL DN", "minus.circle"), ("MUTE ALL", "speaker.slash"),
                ("METER", "chart.bar"), ("REC", "record.circle"), ("COMMS", "headphones"), ("HOME", "house")
            ]
        case .disconnected:
            []
        }
    }

    func makeArtwork() -> [Int: UIImage] {
        let palette: [UIColor] = [
            UIColor(red: 0.07, green: 0.20, blue: 0.31, alpha: 1),
            UIColor(red: 0.15, green: 0.10, blue: 0.27, alpha: 1),
            UIColor(red: 0.10, green: 0.24, blue: 0.22, alpha: 1),
            UIColor(red: 0.29, green: 0.19, blue: 0.10, alpha: 1)
        ]
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96))
        let keys = self.keys
        return Dictionary(uniqueKeysWithValues: keys.enumerated().map { index, key in
            let image = renderer.image { context in
                let background: UIColor
                if key.label == "PROGRAM" || key.label == "MUTE ALL" {
                    background = UIColor(red: 0.70, green: 0.10, blue: 0.17, alpha: 1)
                } else if key.label == "CUT" || key.label == "GO LIVE" {
                    background = UIColor(red: 0.10, green: 0.43, blue: 0.29, alpha: 1)
                } else {
                    background = palette[index / Self.columns]
                }
                background.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 96, height: 96))
                let configuration = UIImage.SymbolConfiguration(pointSize: 30, weight: .medium)
                if let symbol = UIImage(systemName: key.symbol, withConfiguration: configuration) {
                    let scale = min(34 / symbol.size.width, 34 / symbol.size.height)
                    let width = symbol.size.width * scale
                    let height = symbol.size.height * scale
                    symbol.withTintColor(.white, renderingMode: .alwaysOriginal)
                        .draw(in: CGRect(x: (96 - width) / 2, y: 36 - height / 2, width: width, height: height))
                }
                let style = NSMutableParagraphStyle()
                style.alignment = .center
                (key.label as NSString).draw(in: CGRect(x: 1, y: 67, width: 94, height: 24), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 13, weight: .semibold),
                    .foregroundColor: UIColor.white,
                    .paragraphStyle: style
                ])
            }
            return (index, image)
        })
    }
}
#endif
