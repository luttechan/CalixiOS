// macOS CI only. A system notification can cover a simulator screenshot
// even after the requested SwiftUI screen is active. Wait and take a new one.
import Foundation
import CoreGraphics
import ImageIO

guard CommandLine.arguments.count == 2 else { exit(1) }
let url = URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL
guard let source = CGImageSourceCreateWithURL(url, nil),
      let frame = CGImageSourceCreateImageAtIndex(source, 0, nil),
      frame.width == 1170, frame.height == 2532 else {
    print("Unexpected iPhone 13 capture")
    exit(1)
}

func brightness(_ minY: Int, _ maxY: Int) -> Int {
    let width = 48, height = 16
    let area = CGRect(x: 95, y: minY, width: 980, height: maxY - minY)
    guard let band = frame.cropping(to: area),
          let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue) else { exit(1) }
    context.interpolationQuality = .high
    context.draw(band, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let data = context.data else { exit(1) }
    let values = UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: width * height)
    return values.reduce(0) { $0 + Int($1) } / values.count
}

let surrounding = (brightness(30, 109) + brightness(385, 492)) / 2
if brightness(145, 316) - surrounding > 72 {
    print("Waiting for the iOS notification banner to disappear")
    exit(2)
}

