//
//  EmbeddingEstimate.swift
//  FaceAlignmentTest
//
//  Created by Benjamin Lee on 8/26/25.
//

import Foundation

struct EmbeddingEstimate {
    let betaF: Float
    let betaS: Float
    
    var Theta: [Float] /// state matrix, 512x3
    var P: [Float] /// information matrix, 3x3
    var Sigma: [Float] /// covariance matrix diagonal
    
}
