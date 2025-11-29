//
//  Detector.swift
//  FaceAlignmentTest
//
//  Created by Benjamin Lee on 7/14/25.
//

import Foundation
import CoreML
import CoreImage
import Vision

import AVFoundation
import CoreVideo
import CoreImage
import Accelerate


class Detector {
    let model: VNCoreMLModel
    let embedder: GhostFaceNet
    let request: VNCoreMLRequest
    let faceRequest: VNDetectFaceRectanglesRequest
    private let save = false
    private let savePeriod: Int = 6
    private var itersUntilSave: Int
    private var numSaved: Int = 0
    
    init() {
        print("Initializing model...")
        let scrfd = try! SCRFD_640x640(configuration: MLModelConfiguration())
        self.model = try! .init(for: scrfd.model)
        self.embedder = try! GhostFaceNet(configuration: MLModelConfiguration())
        print("initialized")
        
        self.request = VNCoreMLRequest(model: self.model)
        self.request.imageCropAndScaleOption = .scaleFit
        self.itersUntilSave = savePeriod
        
        self.faceRequest = VNDetectFaceRectanglesRequest()
//        print("time,yaw_bin,pitch_bin,yaw,pitch,x_eyeL,y_eyeL,x_eyeR,y_eyeR,x_nose,y_nose,x_mouthL,y_mouthL,x_mouthR,y_mouthR")
        print("pitch,yaw\((0..<512).reduce("") {$0 + ",e\($1)"})")
    }
    
    func predict(_ pixelBuffer: CVPixelBuffer) -> [Detection] {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer)
        let faceHandler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer)
        self.itersUntilSave -= 1
        do {
//            let start = Date()
            try handler.perform([self.request])
            try faceHandler.perform([self.faceRequest])
//            let end = Date()
//            print("Time: \(end.timeIntervalSince(start) * 1000)")
            var dets: [Detection] = []
            
            let width = Float(CVPixelBufferGetWidth(pixelBuffer))
            let height = Float(CVPixelBufferGetHeight(pixelBuffer))
            
            var xScale: Float = width
            var yScale: Float = -height
            var xOffset: Float = 0.0
            var yOffset: Float = 0.0
            
            if width > height {
                yScale = -width
                yOffset = (height + width) * 0.5
            } else if width < height {
                xScale = height
                xOffset = (width - height) * 0.5
            }
            
            let landmarkScale = [[Float]](repeating: [xScale, yScale], count: 5).flatMap { $0 }
            let landmarkOffset = [[Float]](repeating: [xOffset, yOffset], count: 5).flatMap { $0 }
            let boxScale = [xScale, yScale, xScale, yScale]
            let boxOffset = [xOffset, yOffset, 0, 0]
            
            // This is guarunteed to work. Force unwrapping is safe.
            let results = self.request.results as! [VNCoreMLFeatureValueObservation]
            let faceResults = self.faceRequest.results!
            let confidences = results[2].featureValue.shapedArrayValue(of: Float.self)!
            let coordinates = results[1].featureValue.shapedArrayValue(of: Float.self)!
            let landmarks = results[0].featureValue.shapedArrayValue(of: Float.self)!
            
            if let c = confidences.scalar, c <= 0 {
                return []
            }
            
            for (confidence, (box, kps)) in zip(confidences, zip(coordinates, landmarks)) {
                let box = vDSP.add(vDSP.multiply(box.scalars, boxScale), boxOffset).map(CGFloat.init)
                let bbox = CGRect(x: box[0], y: box[1], width: box[2], height: box[3])
                let points = vDSP.add(vDSP.multiply(kps.scalars, landmarkScale), landmarkOffset)
                let score = confidence.scalar ?? 1
                var det = Detection(confidence: score, bbox: bbox, kps: points)
                
//                let start = Date()
                if let warped = applyTransform(to: pixelBuffer, with: det.affineTransform) {
//                    let end = Date()
//                    print("Warped in \(end.timeIntervalSince(start)) seconds")
                    if let embedding = try? embedder.prediction(image: warped) {
                        det.updateEmbedding(embedding.embeddingShapedArray.scalars)
                    }
                    save(warped, pixelBuffer)
                }
                dets.append(det)
            }
            
            var assigned = Set<Int>()
            for face in faceResults {
                let bbox = face.boundingBox.applying(
                    CGAffineTransform(a: CGFloat(width), b: 0,
                                      c: 0, d: CGFloat(height),
                                      tx: CGFloat(boxOffset[0]), ty: 0))
                let pitch = face.pitch as! Float
                let yaw = face.yaw as! Float
                
                var bestIndex: Int? = nil
                var bestIoU: CGFloat = 0.1
                
                for i in dets.indices {
                    if assigned.contains(i) { continue }
                    let iou = dets[i].bbox.iou(bbox)
                    if iou > bestIoU {
                        bestIndex = i
                        bestIoU = iou
                    }
                }
                if let bestIndex {
                    dets[bestIndex].setAttitude(pitch, yaw, faceBox: bbox)
                    assigned.insert(bestIndex)
                }
            }
            return dets
        } catch {
//            print("error:", error)
        }
        return []
    }
    
    func save(_ warped: CVPixelBuffer, _ src: CVPixelBuffer) {
        if itersUntilSave <= 0 && self.save {
            let filename = "Warped-\(numSaved).jpg"
            let filenameSrc = "SRC-\(numSaved).jpg"
            let fileManager = FileManager.default
            if let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first {
                let fileURL = documentsURL.appendingPathComponent(filename)
                let srcURL = documentsURL.appendingPathComponent(filenameSrc)
                try? saveJPEG(from: warped, to: fileURL)
                try? saveJPEG(from: src, to: srcURL)
                numSaved += 1
                print("Saved to \(fileURL)")
            }
            itersUntilSave = savePeriod
        }
    }
}

extension CGRect {
    var area: CGFloat {
        return width * height
    }
    
    func iou(_ rect: CGRect) -> CGFloat {
        let intersectionArea = self.intersection(rect).area
        return intersectionArea / (self.area + rect.area - intersectionArea)
    }
}
