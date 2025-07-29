//
//  CropTest.swift
//  FaceAlignmentTest
//
//  Created by Benjamin Lee on 7/13/25.
//

import Foundation
import CoreGraphics
import CoreImage

final class ImageProcessor {
    static let context = CIContext()
    
    func preprocess(_ image: CGImage) -> CIImage {
        let scaleX = 128.0 / Double(image.width)
        let scaleY = 128.0 / Double(image.height)
        return CIImage(cgImage: image)
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
    }
    
    func postProcess(_ image: CGImage, boundingBox: CGRect, faceLandmarks: [CGPoint]) -> CIImage {
        let scaleX = 128.0 / Double(image.width)
        let scaleY = 128.0 / Double(image.height)
        return CIImage(cgImage: image)
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
    }
    
}
