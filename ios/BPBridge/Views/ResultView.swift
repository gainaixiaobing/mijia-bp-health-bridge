import SwiftUI
import BPBridgeCore

struct ResultView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let payload: ResultPayload

    @State private var person: Person?
    @State private var healthSaved: Bool
    @State private var healthMessage: String

    init(payload: ResultPayload) {
        self.payload = payload
        _healthSaved = State(initialValue: payload.reading.healthSaved)
        switch payload.outcome {
        case .saved:
            _healthMessage = State(initialValue: "已写入 Apple 健康")
        case .localOnly:
            _healthMessage = State(initialValue: "已保存到本机（家人记录不写入健康）")
        case .duplicate:
            _healthMessage = State(initialValue: "这条记录之前已经保存过")
        case .failed(let reason):
            _healthMessage = State(initialValue: "写入失败：\(reason)")
        }
    }

    private var range: ReferenceRange {
        ReferenceRange(systolic: payload.reading.systolic, diastolic: payload.reading.diastolic)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(Color(hex: person?.colorHex ?? "#2BB6B0"))
                        .frame(width: 32, height: 32)
                        .overlay(Text(person?.initial ?? "?").font(.subheadline).foregroundStyle(.white))
                    Text("\(person?.name ?? "某人") 的测量")
                        .font(.headline)
                    Menu {
                        ForEach(app.people) { item in
                            Button(item.name) { reassign(to: item) }
                        }
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.footnote.weight(.semibold))
                    }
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

                if !healthSaved, person?.isOwner == false,
                   let owner = app.people.first(where: \.isOwner) {
                    Button {
                        reassign(to: owner)
                    } label: {
                        Label("这是我在测 · 改到「\(owner.name)」并写入健康", systemImage: "heart.text.square")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.teal.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .foregroundStyle(.teal)
                }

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
        .onAppear { person = app.people.first { $0.id == payload.reading.personID } }
    }

    private func reassign(to target: Person) {
        Task {
            await app.reassign(payload.reading, to: target)
            person = target
            let updated = app.readings.first { $0.id == payload.reading.id }
            healthSaved = updated?.healthSaved ?? false
            if target.isOwner {
                healthMessage = healthSaved ? "已写入 Apple 健康" : "已改为机主，写入健康失败"
            } else {
                healthMessage = "已保存到本机（家人记录不写入健康）"
            }
        }
    }
}
