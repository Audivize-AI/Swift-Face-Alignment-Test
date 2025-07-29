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

public struct Detection {
    public let confidence: Float
    public let bbox: CGRect
    public let kps: [Float]
    public let affineTransform: CGAffineTransform
    public let inverseAffineTransform: CGAffineTransform
    public var embedding: [Float] = []
    
    init(confidence: Float, bbox: CGRect, kps: [Float]) {
        self.confidence = confidence
        self.bbox = bbox
        self.kps = kps
        self.affineTransform = computeAffineTransform(src: self.kps, dst: dst)
        self.inverseAffineTransform = invertAffine(self.affineTransform)
    }
    
    mutating func updateEmbedding(_ embedding: [Float]) {
        self.embedding = embedding
    }
}

func computeAffineTransform(
    src: [Float],
    dst: [Float],
) -> CGAffineTransform {
//    var src = src
//    var dst = dst
    
//    src.removeSubrange(4...5)
//    dst.removeSubrange(4...5)
    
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

/// Inverts a 3×3 row-major affine matrix [r00,r01,tx, r10,r11,ty, 0,0,1].
/// Returns nil if the linear part is singular.
func invertAffine(_ T: CGAffineTransform) -> CGAffineTransform {
    let r00 = T.a, r01 = T.c, tx = T.tx
    let r10 = T.b, r11 = T.d, ty = T.ty
    
    // 1) determinant of the 2×2 linear part
    let det = r00*r11 - r01*r10
    guard det != 0 else { return T }
    let invDet = 1.0 / det
    
    // 2) inverse of R = [[r00,r01],[r10,r11]]
    let i00 =  r11 * invDet
    let i01 = -r01 * invDet
    let i10 = -r10 * invDet
    let i11 =  r00 * invDet
    
    // 3) inverse translation = -R⁻¹ * t
    let itx = -(i00*tx + i01*ty)
    let ity = -(i10*tx + i11*ty)
    
    // 4) pack back into row-major 3×3
    return .init(
        a: i00, b: i10, c: i01, d: i11, tx: itx, ty: ity
    )
}

