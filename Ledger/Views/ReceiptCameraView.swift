import SwiftUI
import AVFoundation
import Photos
import UIKit

/// WhatsApp-style full-screen camera capture view with a live horizontal strip of the user's
/// latest library photos right above the shutter button.
struct ReceiptCameraView: View {
    @Environment(\.dismiss) private var dismiss

    let onSelectImage: (Data) -> Void

    @StateObject private var camera = CameraController()
    @State private var recentAssets: [PHAsset] = []
    @State private var thumbnails: [String: UIImage] = [:]
    @State private var isFlashOn = false
    @State private var isCapturing = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Live camera preview (or calm fallback when running on Simulator / denied)
            if camera.isAuthorized && camera.isConfigured {
                CameraPreviewLayer(session: camera.session)
                    .ignoresSafeArea()
            } else {
                VStack(spacing: 12) {
                    Image(systemName: camera.permissionDenied ? "camera.fill" : "camera")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(Color.white.opacity(0.45))
                    Text(camera.permissionDenied ? "Camera access disabled" : "Camera preview unavailable")
                        .font(AppFont.display(15, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.7))
                    if !recentAssets.isEmpty {
                        Text("You can still pick a recent photo below.")
                            .font(AppFont.display(12))
                            .foregroundStyle(Color.white.opacity(0.45))
                    }
                }
            }

            VStack(spacing: 0) {
                // Top controls: Close (X) and Flash toggle
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(Color.black.opacity(0.45))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Close camera")

                    Spacer()

                    if camera.isConfigured {
                        Button {
                            isFlashOn.toggle()
                        } label: {
                            Image(systemName: isFlashOn ? "bolt.fill" : "bolt.slash")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(isFlashOn ? Palette.butter : .white)
                                .frame(width: 40, height: 40)
                                .background(Color.black.opacity(0.45))
                                .clipShape(Circle())
                        }
                        .accessibilityLabel(isFlashOn ? "Flash on" : "Flash off")
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)

                Spacer()

                // Recent photos horizontal strip right above shutter (WhatsApp style!)
                if !recentAssets.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(recentAssets, id: \.localIdentifier) { asset in
                                Button {
                                    pickAsset(asset)
                                } label: {
                                    Group {
                                        if let img = thumbnails[asset.localIdentifier] {
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                        } else {
                                            Color.white.opacity(0.14)
                                        }
                                    }
                                    .frame(width: 68, height: 68)
                                    .clipped()
                                    .overlay(
                                        Rectangle()
                                            .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                    .padding(.bottom, 18)
                }

                // Shutter button row
                HStack {
                    Spacer()

                    Button {
                        capturePhoto()
                    } label: {
                        ZStack {
                            Circle()
                                .strokeBorder(Color.white, lineWidth: 3)
                                .frame(width: 72, height: 72)
                            Circle()
                                .fill(Color.white.opacity(isCapturing ? 0.5 : 0.94))
                                .frame(width: 58, height: 58)
                        }
                    }
                    .disabled(!camera.isConfigured || isCapturing)
                    .opacity(camera.isConfigured ? 1.0 : 0.35)
                    .accessibilityLabel("Take photo")

                    Spacer()
                }
                .padding(.bottom, 26)
            }
        }
        .onAppear {
            camera.start()
            loadRecentPhotos()
        }
        .onDisappear {
            camera.stop()
        }
    }

    private func capturePhoto() {
        isCapturing = true
        camera.capture(flashOn: isFlashOn) { image in
            isCapturing = false
            guard let image, let data = ImageCompressor.compress(image) else { return }
            onSelectImage(data)
            dismiss()
        }
    }

    private func loadRecentPhotos() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        switch status {
        case .authorized, .limited:
            fetchLatestAssets()
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { newStatus in
                if newStatus == .authorized || newStatus == .limited {
                    DispatchQueue.main.async {
                        fetchLatestAssets()
                    }
                }
            }
        default:
            break
        }
    }

    private func fetchLatestAssets() {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 20
        let fetched = PHAsset.fetchAssets(with: .image, options: options)

        var assets: [PHAsset] = []
        fetched.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        recentAssets = assets

        let manager = PHImageManager.default()
        let targetSize = CGSize(width: 180, height: 180)
        let reqOptions = PHImageRequestOptions()
        reqOptions.deliveryMode = .opportunistic
        reqOptions.isNetworkAccessAllowed = true

        for asset in assets {
            manager.requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: .aspectFill,
                options: reqOptions
            ) { image, _ in
                guard let image else { return }
                DispatchQueue.main.async {
                    thumbnails[asset.localIdentifier] = image
                }
            }
        }
    }

    private func pickAsset(_ asset: PHAsset) {
        let manager = PHImageManager.default()
        let reqOptions = PHImageRequestOptions()
        reqOptions.deliveryMode = .highQualityFormat
        reqOptions.isNetworkAccessAllowed = true

        manager.requestImage(
            for: asset,
            targetSize: CGSize(width: 1400, height: 1400),
            contentMode: .aspectFit,
            options: reqOptions
        ) { image, _ in
            guard let image, let data = ImageCompressor.compress(image) else { return }
            DispatchQueue.main.async {
                onSelectImage(data)
                dismiss()
            }
        }
    }
}

enum ImageCompressor {
    static func compress(_ image: UIImage, maxDimension: CGFloat = 1280, quality: CGFloat = 0.72) -> Data? {
        let size = image.size
        let maxSide = max(size.width, size.height)
        let targetImage: UIImage

        if maxSide > maxDimension && maxSide > 0 {
            let scale = maxDimension / maxSide
            let newSize = CGSize(width: size.width * scale, height: size.height * scale)
            let renderer = UIGraphicsImageRenderer(size: newSize)
            targetImage = renderer.image { _ in
                image.draw(in: CGRect(origin: .zero, size: newSize))
            }
        } else {
            targetImage = image
        }
        return targetImage.jpegData(compressionQuality: quality)
    }

    static func compress(data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        return compress(image)
    }
}

private final class CameraController: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "com.simran.ledger.camera")
    private var captureCompletion: ((UIImage?) -> Void)?

    @Published var isAuthorized = false
    @Published var isConfigured = false
    @Published var permissionDenied = false

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isAuthorized = true
            configureIfNeededAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.isAuthorized = granted
                    self?.permissionDenied = !granted
                    if granted {
                        self?.configureIfNeededAndRun()
                    }
                }
            }
        default:
            isAuthorized = false
            permissionDenied = true
        }
    }

    func stop() {
        queue.async { [weak self] in
            if self?.session.isRunning == true {
                self?.session.stopRunning()
            }
        }
    }

    private func configureIfNeededAndRun() {
        queue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .photo

                guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input),
                      self.session.canAddOutput(self.output) else {
                    self.session.commitConfiguration()
                    return
                }

                self.session.addInput(input)
                self.session.addOutput(self.output)
                self.session.commitConfiguration()

                DispatchQueue.main.async {
                    self.isConfigured = true
                }
            }

            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    func capture(flashOn: Bool, completion: @escaping (UIImage?) -> Void) {
        captureCompletion = completion
        let settings = AVCapturePhotoSettings()
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
           device.hasFlash {
            settings.flashMode = flashOn ? .on : .off
        }
        output.capturePhoto(with: settings, delegate: self)
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let image = photo.fileDataRepresentation().flatMap { UIImage(data: $0) }
        DispatchQueue.main.async { [weak self] in
            self?.captureCompletion?(image)
            self?.captureCompletion = nil
        }
    }
}

private struct CameraPreviewLayer: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var videoPreviewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
