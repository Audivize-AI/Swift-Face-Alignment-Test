//
//  Detection.swift
//  FaceAlignmentTest
//
//  Created by Benjamin Lee on 7/16/25.
//

import Foundation
import CoreGraphics
import Accelerate
import simd
import CoreML


let ref: [(x: Float, y: Float, z: Float)] = [
    (38.2946, 51.6963, -21.6537595378),
    (73.5318, 51.5014, -21.6537595378),
    (56.0252, 71.7366,   0.0000000000),
    (41.5493, 92.3655, -20.0756127104),
    (70.7299, 92.2041, -20.0756127104)
]

/// Reference points for alignment
fileprivate let sz: Float = 112
fileprivate let sc: Float = 1

let dst: [Float] = ref
    .map { (x, y, z) in
        [x, 112 - y]
    }
    .flatMap { $0 }

func makeMLMultiArray(from values: [Float], shape: [Int]) -> MLMultiArray {
    let shaped = MLShapedArray<Float>(scalars: values, shape: shape)
    return MLMultiArray(shaped)
}

public struct Detection {
    nonisolated(unsafe) static let postEstimator = try! PoseMLP(configuration: MLModelConfiguration())
    public let confidence: Float
    public let bbox: CGRect
    public var faceBox: CGRect = .zero
    public let kps: [Float]
    public let warpedKps: [CGPoint]
    public let affineTransform: CGAffineTransform
    public let warpedBox: CGRect
    public var embedding: [Float] = []
    public var pitch: Float
    public var yaw: Float
    
    public var pitchBin: PitchBin = .front
    public var yawBin: YawBin = .front
    public var expression: MouthState = .neutral
    
    init(confidence: Float, bbox: CGRect, kps: [Float]) {
        self.confidence = confidence
        self.bbox = bbox
        self.kps = kps
        let affineTransform = computeAffineTransform(src: self.kps, dst: dst)
        self.affineTransform = affineTransform
        self.warpedKps = stride(from: 0, to: 10, by: 2).map { i in
            CGPoint(
                x: CGFloat(kps[i]),
                y: CGFloat(kps[i+1])
            ).applying(affineTransform)
        }
        let denominator: CGFloat = hypot(affineTransform.a, affineTransform.b)
        self.warpedBox = computeInscribedRectangle(in: bbox, cosTheta: affineTransform.a / denominator, sinTheta: affineTransform.b / denominator)
        
        self.pitch = 0
        self.yaw = 0
        OrientationClassifier.classify(det: &self)
    }
    
    mutating func setAttitude(_ pitch: Float, _ yaw: Float, faceBox: CGRect) {
        let pred = try! Detection.postEstimator.prediction(landmarks: makeMLMultiArray(from: self.warpedKps.flatMap { [Float($0.x), Float($0.y)] }, shape: [1, 10])).attitudeShapedArray.scalars
        let predPitch = Float(pred[0])
        let predYaw = Float(pred[1])
        
//        print(String(format: "Pitch Error: %.4f, Yaw Error: %.4f, Pitch Pred: %.4f, Yaw Pred: %.4f", pitch * 180 / Float.pi - predPitch, yaw * 180 / Float.pi - predYaw, predPitch, predYaw))
        
        
        self.pitch = predPitch
        self.yaw = predYaw
        self.faceBox = faceBox
        let _ = OrientationClassifier.classify(det: &self)
        print("\(self.pitch),\(self.yaw)\(self.embedding.reduce("") {$0 + ",\($1)"})")
//        print(OrientationClassifier.classify(det: &self))
    }
    
    mutating func updateEmbedding(_ embedding: [Float]) {
        self.embedding = embedding
    }
}

func computeInscribedRectangle(in rectangle: CGRect, cosTheta: CGFloat, sinTheta: CGFloat) -> CGRect {
    let center = CGPoint(x: rectangle.midX, y: rectangle.midY)
    let tanTheta = (sinTheta / cosTheta)
    let tan2Theta = tanTheta * tanTheta
    let w2 = rectangle.width * rectangle.width
    let h2 = rectangle.height * rectangle.height
    
    let width = sqrt(abs((w2 - h2 * tan2Theta) / (1 - tan2Theta)))
    let height = sqrt(abs((h2 - w2 * tan2Theta) / (1 - tan2Theta)))
    
    return CGRect(
        x: center.x - width / 2,
        y: center.y - height / 2,
        width: width,
        height: height
    )
}

func computeAffineTransform(
    src: [Float],
    dst: [Float],
) -> CGAffineTransform {
//    var src = src
//    var dst = dst
//    src.removeSubrange(4..<6)
//    dst.removeSubrange(4..<6)
    precondition(src.count == dst.count)
    precondition((src.count & 1) == 0)
    let N2 = src.count
    let M = N2 >> 1
    let invM = 1.0 / Float(M)
    
    // accumulators for sums, sums of squares, and cross‐products
    var sum_sx:    Float = 0
    var sum_sy:    Float = 0
    var sum_dx:    Float = 0
    var sum_dy:    Float = 0
    var sum_sx2:   Float = 0
    var sum_sy2:   Float = 0
    var sum_dx_sx: Float = 0
    var sum_dy_sy: Float = 0
    var sum_dx_sy: Float = 0
    var sum_dy_sx: Float = 0
    
    // one loop over 2*M floats
    for i in stride(from: 0, to: N2, by: 2) {
        let sx = src[i]
        let sy = src[i+1]
        let dx = dst[i]
        let dy = dst[i+1]
        
        sum_sx    += sx
        sum_sy    += sy
        sum_dx    += dx
        sum_dy    += dy
        sum_sx2   += sx*sx
        sum_sy2   += sy*sy
        sum_dx_sx += dx*sx
        sum_dy_sy += dy*sy
        sum_dx_sy += dx*sy
        sum_dy_sx += dy*sx
    }
    
    // means
    let sxMean = sum_sx * invM
    let syMean = sum_sy * invM
    let dxMean = sum_dx * invM
    let dyMean = sum_dy * invM
    
    // variances of src (demeaned)
    let varX = sum_sx2 * invM - sxMean*sxMean
    let varY = sum_sy2 * invM - syMean*syMean
    
    // cross‐covariances (demeaned)
    let sxx = sum_dx_sx * invM - dxMean*sxMean
    let syy = sum_dy_sy * invM - dyMean*syMean
    let sxy = sum_dx_sy * invM - dxMean*syMean
    let syx = sum_dy_sx * invM - dyMean*sxMean
    
    // closed-form rotation (Umeyama Eqn. 40)
    let scale       = 1 / (varX + varY)
    let cosScaled   = (sxx + syy) * scale   // cosθ * scale
    let sinScaled    = (syx - sxy) * scale   // sinθ * scale
    
    // translation (Umeyama)
    let tx = CGFloat(dxMean - (cosScaled*sxMean - sinScaled*syMean))
    let ty = CGFloat(dyMean - (sinScaled*sxMean + cosScaled*syMean))
    let a = CGFloat(cosScaled)
    let b = CGFloat(sinScaled)
    let c = -b
    let d = a
    
    return CGAffineTransform(a: a, b: b, c: c, d: d, tx: tx, ty: ty)
}
