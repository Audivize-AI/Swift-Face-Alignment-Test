// =================================================================
// FILE 2: ContentView.swift
// Replace the contents of the default ContentView.swift
// =================================================================
// This file now contains the main SwiftUI view AND the UIKit views
// responsible for rendering the camera feed and bounding boxes correctly.

import SwiftUI
import Vision
import AVFoundation
import Accelerate
import DequeModule

// A custom UIView for drawing the bounding boxes. This is more reliable
// than SwiftUI for this use case because its coordinate system is
// directly tied to the camera preview layer's frame.
class DrawingView: UIView {
    var faces: [Detection] = [] {
        // When this property is set, redraw the view.
        didSet {
            // Must be called on the main thread.
            DispatchQueue.main.async {
                self.setNeedsDisplay()
            }
        }
    }
//    var lastEmbeddings: Deque<[Float]> = []
    var maxEmbedding: [Float] = [Float](repeating: -100, count: 512)
    var minEmbedding: [Float] = [Float](repeating: 100, count: 512)
    var sumEmbeddings: [Float] = [Float](repeating: 0, count: 512)
    var numEmbeddings: Int = 0
    var order: [Int] = []

    var drawRect: CGRect = .zero
    var scale: CGSize = .zero
    var videoSize: CGSize = .zero
    
    var startTime: Double
    
    init(frame: CGRect, videoSize: CGSize, orientation: CGImagePropertyOrientation) {
        self.startTime = Date().timeIntervalSince1970
        var frame = frame
        if (frame.width > frame.height) != (videoSize.width > videoSize.height) {
            frame = CGRect(x: frame.origin.y,
                           y: frame.origin.x,
                           width: frame.height,
                           height: frame.width)
        }
        super.init(frame: frame)
        
        backgroundColor = .clear // Make it transparent
        isOpaque = false
        
        let frameAspectRatio = self.bounds.width / self.bounds.height
        let videoAspectRatio = videoSize.width / videoSize.height
        
        if (videoAspectRatio > frameAspectRatio) {
            // video is too wide -> fix x-axis
            // let drawingWidth = self.bounds.height * videoAspectRatio
            let drawingHeight = self.bounds.width / videoAspectRatio
            self.drawRect = CGRect(
                x: 0,
                y: (self.bounds.height - drawingHeight) / 2,
                width: self.bounds.width,
                height: drawingHeight
            )
            
            self.scale = .init(
                width: self.bounds.width / videoSize.width,
                height: drawingHeight / videoSize.height
            )
        } else {
            // video is too tall -> fix y-axis
            // let drawingHeight = self.bounds.width / videoAspectRatio
            let drawingWidth = self.bounds.height * videoAspectRatio
            self.drawRect = CGRect(
                x: (self.bounds.width - drawingWidth) / 2,  // 0,
                y: 0,                                       // (self.bounds.height - drawingHeight) / 2,
                width: drawingWidth,                        // self.bounds.width,
                height: self.bounds.height                  // drawingHeight
            )
            
            self.scale = .init(
                width: drawingWidth / videoSize.width,
                height: self.bounds.height / videoSize.height
            )
        }
        
        self.videoSize = videoSize
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func draw(_ rect: CGRect) {
        super.draw(rect)
        
        guard let context = UIGraphicsGetCurrentContext() else { return }
        
        context.setLineWidth(3)
        
        let transformToScreen = CGAffineTransform(
            a: -scale.width,
            b: 0,
            c: 0,
            d: -scale.height,
            tx: drawRect.origin.x + videoSize.width * scale.width,
            ty: drawRect.origin.y + videoSize.height * scale.width
        )
        
        let transformToTopRight = CGAffineTransform(translationX: -24, y: 168-drawRect.height)
        
        context.setStrokeColor(UIColor.white.cgColor)
        let cropRect = CGRect(x: 0, y: 0, width: 168, height: 168)
            .applying(transformToScreen
                .concatenating(transformToTopRight))
        context.stroke(cropRect)
        context.setFillColor(UIColor.white.cgColor)
        for i in stride(from: 0, to: dst.count, by: 2) {
            // draw a dot at each point
            let x = CGFloat(dst[i] * 1.5)
            let y = CGFloat(dst[i + 1] * 1.5)
            let p = CGPoint(x: x, y: y)
                .applying(transformToScreen
                    .concatenating(transformToTopRight))
            let pRect = CGRect(x: p.x - 6,
                               y: p.y - 6,
                               width: 12, height: 12)
            context.fillEllipse(in: pRect)
        }
        
        let alignedString = "Aligned (white\nis reference)"
        let alignedAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 18, weight: .bold),
            .foregroundColor: UIColor.white,
            .backgroundColor: UIColor.black.withAlphaComponent(0.5)
        ]
        let alignedTextPoint = CGPoint(x: cropRect.origin.x, y: cropRect.origin.y - 50)
        alignedString.draw(at: alignedTextPoint, withAttributes: alignedAttributes)
        
        for face in faces {
            let box = face.bbox
            let alignedBox = face.bbox
                .applying(face.affineTransform)
                .applying(CGAffineTransform(scaleX: 1.5, y: 1.5))
            let innerBox = face.warpedBox
//                .applying(CGAffineTransform(scaleX: 1.5, y: 1.5))
                .applying(transformToScreen)
            let kps = face.kps
            
            let faceRect = box.applying(transformToScreen)
            let alignedRect = alignedBox
                .applying(transformToScreen
                    .concatenating(transformToTopRight))
            
            var color: [CGFloat] = [0, 0, 0]
            switch face.yawBin {
            case .left90:
                color = [1, 0, 0]
            case .left:
                color = [1, 0.67, 0]
            case .front:
                color = [0, 1, 0]
            case .right:
                color = [0, 0.75, 1]
            case .right90:
                color = [0.67, 0, 1]
            }
            switch face.pitchBin {
            case .down90:
                color = color.map { $0 * 0.25 }
            case .down:
                color = color.map { $0 * 0.5 }
            case .front:
                color = color.map { $0 * 0.85 }
            case .up:
                color = color.map { min(1, $0 + 0.67) }
            case .up90:
                color = color.map { min(1, $0 + 0.875) }
            }
            
            context.setStrokeColor(UIColor(red: color[0], green: color[1], blue: color[2], alpha: 1).cgColor)
                
            switch face.expression {
            case .smile:
                context.setLineWidth(8)
            case .open:
                context.setLineDash(phase: 0, lengths: [10])
            case .neutral:
                context.setLineDash(phase: 0, lengths: [])
                context.setLineWidth(3)
            }
            context.stroke(faceRect)
            context.stroke(alignedRect)
//            context.stroke(innerBox)
            context.setLineWidth(3)
            context.setStrokeColor(UIColor.black.cgColor)
            context.stroke(face.faceBox.applying(transformToScreen))
            
            // draw pitch and yaw stuff
            let attitudeMarker = CGPoint(x: cropRect.midX - (168 * CGFloat(face.yaw / .pi)),
                                         y: cropRect.midY - (168 * CGFloat(face.pitch / .pi)))
            
            let attitudeRect = CGRect(x: attitudeMarker.x - 3,
                                      y: attitudeMarker.y - 3,
                                      width: 6, height: 6)
            context.setFillColor(UIColor.green.cgColor)
            context.fillEllipse(in: attitudeRect)
            
            let attitudeString = String(format: "(%.2f, %.2f)", face.yaw, face.pitch)
            let attitudeAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 18, weight: .bold),
                .foregroundColor: UIColor.green,
                .backgroundColor: UIColor.black.withAlphaComponent(0.5),
            ]
            attitudeString.draw(at: attitudeMarker.applying(CGAffineTransform(translationX: -50, y: -45)), withAttributes: attitudeAttributes)
            
            for (i, kp) in zip(stride(from: 0, to: kps.count, by: 2), face.warpedKps) {
                // draw a dot at each point
                let x = CGFloat(kps[i])
                let y = CGFloat(kps[i + 1])
                let pAligned = kp.applying(CGAffineTransform(scaleX: 1.5, y: 1.5)
                    .concatenating(transformToScreen)
                    .concatenating(transformToTopRight)
                )
                let pFace = CGPoint(x: x, y: y).applying(transformToScreen)
                
                let alignedRect = CGRect(x: pAligned.x - 3,
                                         y: pAligned.y - 3,
                                         width: 6, height: 6)
                let faceRect = CGRect(x: pFace.x - 3,
                                      y: pFace.y - 3,
                                      width: 6, height: 6)
                              
                context.setFillColor(UIColor.red.cgColor)
                context.fillEllipse(in: alignedRect)
                context.setFillColor(UIColor.green.cgColor)
                context.fillEllipse(in: faceRect)
            }
            
            let confidenceString = String(format: "Confidence: %.2f", face.confidence * 100) + "%"
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 18, weight: .bold),
                .foregroundColor: UIColor.green,
                .backgroundColor: UIColor.black.withAlphaComponent(0.5)
            ]
            let textPoint = CGPoint(x: faceRect.origin.x, y: faceRect.origin.y)
            confidenceString.draw(at: textPoint, withAttributes: attributes)
        }
        
        var colors = Utils.ML.linspace(from: 0, to: 1, count: 29).map {
            UIColor(hue: 0, saturation: 0, brightness: 1-$0, alpha: 0.25)
        }
        colors.append(UIColor.red)
        
        if let lastDet = faces.last(where: {$0.embedding.isEmpty == false}) {
            var embedding = lastDet.embedding
            let normalization: Float = 1 // sqrt(vDSP.sumOfSquares(embedding))
            embedding = vDSP.multiply(normalization, embedding)

            self.maxEmbedding = vDSP.maximum(embedding, self.maxEmbedding)
            self.minEmbedding = vDSP.minimum(embedding, self.minEmbedding)
            if self.numEmbeddings < 300 {
                self.sumEmbeddings = vDSP.add(embedding, self.sumEmbeddings)
                self.numEmbeddings += 1
//                print("updating embedding centroid")
            }

            order = (0..<512).sorted { sumEmbeddings[$0] > sumEmbeddings[$1] }

            let xVec = Utils.ML.linspace(past: self.drawRect.minX, to: drawRect.maxX, count: 512)
            let width = (drawRect.width) / (CGFloat(512))
            let yOff = drawRect.maxY
            let scale: CGFloat = 20

            context.setFillColor(UIColor.white.cgColor)

            for (x, i) in zip(xVec, order) {
                let eMin = minEmbedding[i]
                let eMax = maxEmbedding[i]
                let rect = CGRect(x: x,
                                  y: yOff + CGFloat(eMin) * scale,
                                  width: width,
                                  height: CGFloat(eMax - eMin) * scale)
                context.fill(rect)
            }

            let meanEmbedding = vDSP.multiply(1.0 / Float(numEmbeddings), sumEmbeddings)
            
            let cosineDistance = 1 - vDSP.dot(embedding, meanEmbedding) / (sqrt(vDSP.sumOfSquares(embedding) * vDSP.sumOfSquares(meanEmbedding)))
//            print("Cosine Distance:", cosineDistance, "pitch: \(lastDet.pitch), yaw: \(lastDet.yaw)")
            for (x, i) in zip(xVec, order) {
                let e = embedding[i]
                let eDev = meanEmbedding[i]
                let rectDev = CGRect(x: x, y: yOff, width: width, height: CGFloat(eDev) * scale)
                let rect = CGRect(x: x, y: yOff, width: width, height: CGFloat(e) * scale)
                context.setFillColor(UIColor.red.cgColor)
                context.fill(rect)
                context.setFillColor(UIColor.blue.withAlphaComponent(0.5).cgColor)
                context.fill(rectDev)
            }
        }
    }
}

// The UIViewRepresentable now manages a container view that holds both
// the camera preview layer and the drawing view on top.
struct CameraPreview: UIViewRepresentable {
    @ObservedObject var cameraManager: AVManager
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: UIScreen.main.bounds)
        
        // Setup the preview layer
        view.layer.addSublayer(cameraManager.previewLayer)
        
        // Setup the drawing layer
        let drawingView = DrawingView(frame: view.bounds, videoSize: Global.videoSize, orientation: .leftMirrored)
        
        drawingView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(drawingView)
        
        // Store the views in the coordinator to update them later
        context.coordinator.previewLayer = cameraManager.previewLayer
        context.coordinator.previewLayer?.videoGravity = .resizeAspect
        context.coordinator.previewLayer?.masksToBounds = false
        context.coordinator.drawingView = drawingView
        context.coordinator.previewLayer?.frame = view.bounds
//        context.coordinator.previewLayer?.anchorPoint = .init(x: 0.5, y: 0.5)
//        context.coordinator.previewLayer?.position    = .init(x: view.bounds.midX,
//                                                              y: view.bounds.midY)
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        // Update layer frames on size change
        context.coordinator.drawingView?.frame = uiView.bounds
        // Pass the latest bounding boxes to the drawing view
        // The drawingView will automatically redraw itself when this property is set.
        uiView.clipsToBounds = false
        context.coordinator.drawingView?.faces = cameraManager.detections
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    // Coordinator to hold references to our UIKit views
    class Coordinator {
        var previewLayer: AVCaptureVideoPreviewLayer?
        var drawingView: DrawingView?
    }
}

struct ContentView: View {
    @StateObject private var cameraManager = AVManager(cameraAngle: ContentView.getCameraAngle())
    
    var body: some View {
        CameraPreview(cameraManager: cameraManager)
            .ignoresSafeArea()
            .onAppear(perform: cameraManager.startSession)
            .onDisappear(perform: cameraManager.stopSession)
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
                guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene else {
                    return
                }
                let ifaceOrientation = windowScene.interfaceOrientation
                cameraManager.updateVideoOrientation(for: ifaceOrientation)
            }
    }
    
    private static func getCameraAngle() -> CGFloat {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene else {
            return 0.0
        }
        
        switch windowScene.interfaceOrientation {
        case .landscapeRight:
            return 180.0
        case .landscapeLeft:
            return 0.0
        default:
            print("WARNING: Unsupported interface orientation: \(windowScene.interfaceOrientation)")
            return 0.0
        }
    }
}

