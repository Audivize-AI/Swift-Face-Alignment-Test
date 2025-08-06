//
//  OrientationClassifier.swift
//  FaceAlignmentTest
//
//  Created by Benjamin Lee on 8/5/25.
//

import Foundation


public enum PitchBin: CaseIterable {
    case up
    case front
    case down
    
    var name: String {
        switch self {
        case .up: return "up"
        case .front: return "front"
        case .down: return "down"
        }
    }
}

public enum YawBin: CaseIterable {
    case right90
    case right
    case front
    case left
    case left90
    
    var name: String {
        switch self {
        case .right90: return "right90"
        case .right: return "right"
        case .front: return "front"
        case .left: return "left"
        case .left90: return "left90"
        }
    }
}

struct OrientationClassifier {
    static let yawPartitions: [Float] = [-Float.pi/3, -Float.pi/6, Float.pi/6, Float.pi/3]
    static let pitchPartitions: [Float] = [-Float.pi/8, Float.pi/8]
    
    @discardableResult
    static func classify(det: inout Detection) -> String {
        var yawBin: YawBin = .front
        var pitchBin: PitchBin = .front
        
        var foundPitch = false
        var foundYaw = false
        
        for (i, partition) in yawPartitions.enumerated() {
            if det.yaw < partition {
                yawBin = YawBin.allCases[i]
                foundYaw = true
                break
            }
        }
        if !foundYaw {
            yawBin = YawBin.allCases.last!
        }
        
        for (i, partition) in pitchPartitions.enumerated() {
            if det.pitch < partition {
                pitchBin = PitchBin.allCases[i]
                foundPitch = true
                break
            }
        }
        if !foundPitch {
            pitchBin = PitchBin.allCases.last!
        }
        
        det.pitchBin = pitchBin
        det.yawBin = yawBin
        
        return "\(yawBin.name),\(pitchBin.name),\(det.yaw),\(det.pitch),\(det.warpedKps.map { "\($0.x),\($0.y)" }.joined(separator: ","))"
    }
}
