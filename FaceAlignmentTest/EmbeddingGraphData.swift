//
//  EmbeddingGraphData.swift
//  FaceAlignmentTest
//
//  Created by Benjamin Lee on 8/26/25.
//

import Foundation

struct EmbeddingGraph {
    var embeddings: FaceEmbedding = .init()
    var order: [Int] = []
    var meanEmbedding: [Float] = []
    
    mutating func update(with embedding: [Float], landmarks: [CGPoint]) {
        self.embeddings.update(with: embedding, landmarks: landmarks)
        self.meanEmbedding = self.embeddings.estimateEmbedding(for: landmarks)
        self.order = (0..<512).sorted {
            self.meanEmbedding[$0] > self.meanEmbedding[$1]
        }
    }
}
