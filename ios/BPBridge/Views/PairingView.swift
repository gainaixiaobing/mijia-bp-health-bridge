import AVFoundation
import SwiftUI
import BPBridgeCore

struct PairingView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                #if targetEnvironment(simulator)
                Text("模拟器没有摄像头，请在真机上扫码绑定。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 280)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                #else
                QRScannerView { code in handle(code) }
                    .frame(maxWidth: .infinity, minHeight: 320, maxHeight: 420)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal)
                #endif

                Text("在 Mac 上运行 scripts/make_pairing_qr.py 生成二维码，扫一下即可完成绑定。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                Text("二维码里含设备密钥：不要截图、不要发给别人；绑定完成后请删除图片。")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                Spacer()
            }
            .padding(.top, 12)
            .navigationTitle("绑定血压计")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func handle(_ code: String) {
        guard let data = code.data(using: .utf8),
              let payload = try? JSONDecoder().decode(PairingPayload.self, from: data)
        else {
            message = "这不是血压桥的绑定二维码"
            return
        }
        do {
            try app.applyPairing(payload)
            dismiss()
        } catch PairingPayload.ValidationError.unsupportedVersion {
            message = "二维码版本不支持，请更新 App"
        } catch PairingPayload.ValidationError.wrongProductID {
            message = "二维码不是这台血压计（产品 ID 不匹配）"
        } catch PairingPayload.ValidationError.invalidMAC {
            message = "二维码里的 MAC 格式不对"
        } catch PairingPayload.ValidationError.invalidBindkey {
            message = "二维码里的密钥格式不对"
        } catch {
            message = "绑定失败：\(error.localizedDescription)"
        }
    }
}

struct QRScannerView: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeUIViewController(context: Context) -> ScannerViewController {
        let controller = ScannerViewController()
        controller.onCode = onCode
        return controller
    }

    func updateUIViewController(_ controller: ScannerViewController, context: Context) {}
}

final class ScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    private let session = AVCaptureSession()
    private var preview: AVCaptureVideoPreviewLayer?
    private var handled = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input)
        else { return }

        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.frame = view.bounds
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        preview = layer

        DispatchQueue.global(qos: .userInitiated).async { [session] in
            session.startRunning()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        session.stopRunning()
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !handled,
              let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              object.type == .qr,
              let value = object.stringValue
        else { return }
        handled = true
        session.stopRunning()
        onCode?(value)
    }
}
