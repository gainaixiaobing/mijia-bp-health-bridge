import SwiftUI
import UIKit
import BPBridgeCore

struct MeasuringView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let onMeasured: (BPX1Measurement) -> Void

    @State private var remaining = 90
    @State private var pulse = false
    @State private var message: String?

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(spacing: 28) {
                Spacer()
                Text("请现在开始测量")
                    .font(.largeTitle.weight(.semibold))

                ZStack {
                    ForEach(0..<3) { ring in
                        Circle()
                            .stroke(Color.teal.opacity(0.25), lineWidth: 2)
                            .frame(width: 160, height: 160)
                            .scaleEffect(pulse ? 1.35 + Double(ring) * 0.12 : 0.8)
                            .opacity(pulse ? 0 : 1)
                            .animation(
                                .easeOut(duration: 1.8)
                                    .repeatForever(autoreverses: false)
                                    .delay(Double(ring) * 0.6),
                                value: pulse
                            )
                    }
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 56, weight: .light))
                        .foregroundStyle(.teal)
                }
                .frame(height: 240)

                Text("剩余 \(remaining) 秒")
                    .font(.title2.monospacedDigit())

                if let person = app.currentPerson {
                    Text("正在为 \(person.name) 记录")
                        .font(.headline)
                }

                Text("保持 App 在前台，血压计只在测完后广播一次")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 32)
                        .multilineTextAlignment(.center)
                }

                Spacer()

                Button("取消") { dismiss() }
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 32)
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            pulse = true
            app.scanner.start { measurement in
                onMeasured(measurement)
            }
            if let error = app.scanner.lastError { message = error }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            app.scanner.stop()
        }
        .onReceive(timer) { _ in
            guard remaining > 0 else { return }
            remaining -= 1
            if let error = app.scanner.lastError { message = error }
            if remaining == 0 {
                app.scanner.stop()
                message = "没有收到测量数据。请确认血压计已开机、在蓝牙范围内，并按了开始。"
            }
        }
    }
}
