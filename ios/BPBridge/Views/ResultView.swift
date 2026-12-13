import SwiftUI
import BPBridgeCore

struct ResultView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let payload: ResultPayload

    @State private var healthSaved: Bool
    @State private var healthMessage: String

    init(payload: ResultPayload) {
        self.payload = payload
        _healthSaved = State(initialValue: payload.reading.healthSaved)
        switch payload.outcome {
        case .saved:
            _healthMessage = State(initialValue: "已写入 Apple 健康")
        case .duplicate:
            _healthMessage = State(initialValue: "这条记录之前已经保存过")
        case .failed(let reason):
            _healthMessage = State(initialValue: "未写入健康：\(reason)")
        }
    }

    private var range: ReferenceRange {
        ReferenceRange(systolic: payload.reading.systolic, diastolic: payload.reading.diastolic)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                HStack(spacing: 10) {
                    Image(systemName: "waveform.path.ecg")
                        .foregroundStyle(.teal)
                    Text("本次测量")
                        .font(.headline)
                }

                HStack(alignment: .firstTextBaseline) {
                    Text("\(payload.reading.systolic)")
                    Text("/").foregroundStyle(.secondary)
                    Text("\(payload.reading.diastolic)")
                }
                .font(.system(size: 72, weight: .light, design: .rounded))
                .monospacedDigit()

                HStack(spacing: 6) {
                    Image(systemName: "heart")
                    Text("脉搏 \(payload.reading.pulse) 次/分")
                }
                .font(.title3)
                .foregroundStyle(.secondary)

                Text(payload.reading.measuredAt.formatted(date: .numeric, time: .shortened))
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                VStack(spacing: 6) {
                    Text("参考范围：\(range.rawValue)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(range.color)
                    Text(ReferenceRange.disclaimer)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if payload.reading.irregularHeartbeat {
                    Text("设备提示心律不齐，仅供参考")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }

                Text(healthMessage)
                    .font(.footnote)
                    .foregroundStyle(healthSaved ? Color.teal : Color.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Text("完成")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.teal, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(.white)
                }
            }
            .padding(24)
            .navigationTitle("测量结果")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
