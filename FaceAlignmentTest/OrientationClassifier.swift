//
//  OrientationClassifier.swift
//  FaceAlignmentTest
//
//  Created by Benjamin Lee on 8/5/25.
//

import Foundation


public enum PitchBin: CaseIterable {
    case up90
    case up
    case front
    case down
    case down90
    
    var name: String {
        switch self {
        case .up90: return "up90"
        case .up: return "up"
        case .front: return "front"
        case .down: return "down"
        case .down90: return "down90"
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

public enum MouthState: CaseIterable {
    case neutral
    case smile
    case open
}

struct OrientationClassifier {
    static let startTime = Date()
    
    // yaw thresholds
    private static let yawThreshold: CGFloat = 0.245
    private static let yaw90Threshold: CGFloat = 0.733
    
    // pitch thresholds
    private static let upThreshold: CGFloat = 0.245
    private static let up90Threshold: CGFloat = 0.337
    private static let downThreshold: CGFloat = -0.149
    private static let down90Threshold: CGFloat = -0.245
    
    // expression thresholds
    private static let smileDownThreshold: CGFloat = 0.80
    private static let smileUpThreshold: CGFloat = 0.875
    
    // expression offsets
    private static let smileDownOffset: CGFloat = 0.10
    private static let smileUpOffset: CGFloat = 0.05
    
    @discardableResult
    static func classify(det: inout Detection) -> String {
        let time = Date().timeIntervalSince(startTime)
        let leftX = (det.warpedKps[0].x + det.warpedKps[3].x) / 2
        let rightX = (det.warpedKps[1].x + det.warpedKps[4].x) / 2
        let topY = (det.warpedKps[0].y + det.warpedKps[1].y) / 2
        let bottomY = (det.warpedKps[3].y + det.warpedKps[4].y) / 2
        let midX = (leftX + rightX) / 2
        let midY = (topY + bottomY) / 2
        let noseX = det.warpedKps[2].x
        let noseY = det.warpedKps[2].y
        
        let width = abs(rightX - leftX)
        let height = abs(topY - bottomY)
        
        let yawRatio = atan((noseX - midX) / width)
        
        var yawBin: YawBin
        var pitchBin: PitchBin
        var expression: MouthState
    
        if yawRatio > yawThreshold {
            if yawRatio > yaw90Threshold {
                yawBin = .left90
            } else {
                yawBin = .left
            }
        } else if yawRatio < -yawThreshold {
            if yawRatio < -yaw90Threshold {
                yawBin = .right90
            } else {
                yawBin = .right
            }
        } else {
            yawBin = .front
        }
        
        // expression
        let mouthWidth = hypot(det.warpedKps[4].x - det.warpedKps[3].x, det.warpedKps[4].y - det.warpedKps[3].y)
        let eyeWidth = hypot(det.warpedKps[1].x - det.warpedKps[0].x, det.warpedKps[1].y - det.warpedKps[0].y)
        
        var pitchRatio = (noseY - midY) / height
        
        // facial expression
        let smileThreshold = pitchRatio > 0 ? smileUpThreshold : smileDownThreshold
        
        if mouthWidth > eyeWidth * smileThreshold {
            expression = .smile
            pitchRatio += pitchRatio > 0 ? smileUpOffset : smileDownOffset
        } else {
            expression = .neutral
        }
        
        // pitch bin
        pitchRatio = atan(pitchRatio)
        
        if pitchRatio > up90Threshold {
            pitchBin = .up90
        } else if pitchRatio > upThreshold {
            pitchBin = .up
        } else if pitchRatio > downThreshold {
            pitchBin = .front
        } else if pitchRatio > down90Threshold {
            pitchBin = .down
        } else {
            pitchBin = .down90
        }
        
        det.pitchBin = pitchBin
        det.yawBin = yawBin
        det.expression = expression
        det.yaw = Float(yawRatio)
        det.pitch = Float(pitchRatio)
        
        return "\(time),\(det.yawBin.name),\(det.pitchBin.name),\(det.yaw),\(det.pitch),\(det.warpedKps.map { "\($0.x),\($0.y)" }.joined(separator: ","))"
    }
}
