//
//  SaveJPG.swift
//  FaceAlignmentTest
//
//  Created by Benjamin Lee on 7/17/25.
//

import Foundation
import CoreImage
import CoreVideo

/// Saves a CVPixelBuffer to a JPEG file.
/// - Parameters:
///   - pixelBuffer: the source buffer
///   - url: destination file URL
///   - quality: JPEG compression (0.0–1.0)
func saveJPEG(from pixelBuffer: CVPixelBuffer,
              to url: URL,
              quality: CGFloat = 0.9) throws
{
    // 1. Lock for safe CPU access (read-only)
    CVPixelBufferLockBaseAddress(pixelBuffer, [.readOnly])

    // 2. Wrap buffer in CIImage
    let ciImage = CIImage(cvPixelBuffer: pixelBuffer)

    // 3. Create CIContext (reuse for multiple calls if needed)
    let context = CIContext()

    // 4. Render JPEG data
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let data = context.jpegRepresentation(
                        of: ciImage,
                        colorSpace: colorSpace,
                        options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: quality]
                     ) else {
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [.readOnly])
        throw NSError(domain: "JPEGError", code: -1, userInfo: nil)
    }

    // 5. Unlock buffer
    CVPixelBufferUnlockBaseAddress(pixelBuffer, [.readOnly])

    // 6. Write to disk
    try data.write(to: url, options: .atomic)
}
