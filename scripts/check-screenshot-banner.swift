import CoreGraphics
import Darwin
import Foundation
import ImageIO

guard CommandLine.arguments.count == 2,
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
      let header = image.cropping(to: CGRect(x: image.width * 18 / 100, y: image.height * 4 / 100,
                                           width: image.width * 64 / 100, height: image.height * 16 / 100)),
      let context = CGContext(data: nil, width: 80, height: 32, bitsPerComponent: 8, bytesPerRow: 80,
                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
      let data = context.data else {
    fputs("Could not inspect screenshot header.\n", stderr)
    exit(1)
}

context.draw(header, in: CGRect(x: 0, y: 0, width: 80, height: 16))
let pixels = data.assumingMemoryBound(to: UInt8.self)
// A notification banner puts a broad light panel below the status bar. Test rows
// individually so the dark space above and below the banner can't hide it.
let isPhone = Double(image.height) / Double(image.width) > 1.8
let minimumBrightPixels = isPhone ? 48 : 23
var consecutiveRows = 0
for row in 0..<32 {
    let offset = row * 80
    let brightPixels = (offset..<(offset + 80)).reduce(0) { $0 + (pixels[$1] > 65 ? 1 : 0) }
    consecutiveRows = brightPixels >= minimumBrightPixels ? consecutiveRows + 1 : 0
    if consecutiveRows >= 3 { exit(3) }
}
exit(0)
