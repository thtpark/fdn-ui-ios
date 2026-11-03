import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 3 else {
  fatalError("Usage: swift prepare-app-icon.swift INPUT_PNG OUTPUT_PNG")
}
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = URL(fileURLWithPath: CommandLine.arguments[2])
guard
  let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
  let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil),
  let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
  let context = CGContext(
    data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
    space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
else { fatalError("Could not load or allocate app icon") }

let bounds = CGRect(x: 0, y: 0, width: 1024, height: 1024)
context.setFillColor(red: 0.06, green: 0.19, blue: 0.22, alpha: 1)
context.fill(bounds)
context.draw(image, in: bounds)

guard
  let opaqueImage = context.makeImage(),
  let imageDestination = CGImageDestinationCreateWithURL(
    destination as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fatalError("Could not create opaque app icon") }
CGImageDestinationAddImage(imageDestination, opaqueImage, nil)
guard CGImageDestinationFinalize(imageDestination) else {
  fatalError("Could not write opaque app icon")
}
