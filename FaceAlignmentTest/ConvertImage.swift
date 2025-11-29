import Foundation
import UIKit


func pixelBuffer(from imageURL: URL, targetSize: CGSize) -> CVPixelBuffer? {
    // Load CGImage
    guard let cgImage = UIImage(contentsOfFile: imageURL.path)?.cgImage else {
        print("Failed to load image from: \(imageURL.path)")
        return nil
    }
    let width = Int(targetSize.width)
    let height = Int(targetSize.height)

    // Create pixel buffer attributes
    let attrs: [NSString: Any] = [
        kCVPixelBufferCGImageCompatibilityKey: true,
        kCVPixelBufferCGBitmapContextCompatibilityKey: true,
        kCVPixelBufferIOSurfacePropertiesKey: [:]
    ]
    var pixelBuffer: CVPixelBuffer?
    let status = CVPixelBufferCreate(
        kCFAllocatorDefault,
        width,
        height,
        kCVPixelFormatType_32BGRA,
        attrs as CFDictionary,
        &pixelBuffer
    )
    guard status == kCVReturnSuccess, let buffer = pixelBuffer else {
        print("Failed to create pixel buffer: \(status)")
        return nil
    }

    // Render using Core Image
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }

    let ciContext = CIContext(options: nil)
    let ciImage = CIImage(cgImage: cgImage)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let rect = CGRect(x: 0, y: 0, width: width, height: height)
    ciContext.render(ciImage, to: buffer, bounds: rect, colorSpace: colorSpace)

    return buffer
}
