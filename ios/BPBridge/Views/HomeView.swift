import SwiftUI
import UIKit
import BPBridgeCore

struct HomeView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingPairing = false
    @State private var measuring = false
    @State private var result: ResultPayload?
    @State private var showingPersonEditor = false

    private var person: Person? { app.currentPerson }
    private var last: Reading? { app.lastReading(for: person?.id) }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                statusRow
                personBar
                readingBlock
                if let last {
                    Text("参考范围：\(ReferenceRange(systolic: last.systolic, diastolic: last.diastolic).rawValue) · \(ReferenceRange.disclaimer)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                primaryButton
                NavigationLink {
                    HistoryView()
                } label: {
                    Text("查看历史")
                        .font(.body.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.teal.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                }
                .foregroundStyle(.teal)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("血压桥")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape")
                }
            }
        }
        .sheet(isPresented: $showingPairing) {
            PairingView()
        }
        .sheet(isPresented: $showingPersonEditor) {
            PersonEditorView()
        }
        .fullScreenCover(isPresented: $measuring) {
            MeasuringView { measurement in
                handle(measurement)
            }
        }
        .sheet(item: $result) { payload in
            ResultView(payload: payload)
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            app.startStandby()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            app.stopStandby()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                UIApplication.shared.isIdleTimerDisabled = true
                app.startStandby()
            } else {
                app.stopStandby()
            }
        }
        .onReceive(app.$pendingMeasurement.compactMap { $0 }) { measurement in
            app.pendingMeasurement = nil
            handle(measurement)
        }
    }

    private var statusRow: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(app.isPaired ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(statusText(at: context.date))
                    .font(.footnote)
                    .foregroundStyle(app.isStandby ? Color.teal : Color.secondary)
            }
            Spacer()
            Text(app.healthStatus == "已授权" ? "健康已授权" : "健康未授权")
                .font(.footnote)
                .foregroundStyle(app.healthStatus == "已授权" ? Color.secondary : Color.orange)
        }
    }

    private func statusText(at date: Date) -> String {
        guard app.isPaired else { return "尚未绑定血压计" }
        guard let end = app.standbyEndsAt else { return "血压计已就绪" }
        let remaining = max(0, Int(end.timeIntervalSince(date).rounded(.up)))
        let name = app.currentPerson?.name ?? "?"
        if app.currentPerson?.isOwner == true {
            return "正在等血压计… 剩 \(remaining) 秒，直接按血压计"
        }
        return "正在为「\(name)」记录 · 不写入健康（剩 \(remaining) 秒）"
    }

    private var personBar: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(app.people) { item in
                    Button {
                        app.select(item)
                    } label: {
                        Label(item.name, systemImage: item.id == person?.id ? "checkmark" : "")
                    }
                }
                Divider()
                Button("管理人员") { showingPersonEditor = true }
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(Color(hex: person?.colorHex ?? "#2BB6B0"))
                        .frame(width: 44, height: 44)
                        .overlay(
                            Text(person?.initial ?? "?")
                                .font(.headline)
                                .foregroundStyle(.white)
                        )
                    Text(person?.name ?? "未选择")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button {
                showingPersonEditor = true
            } label: {
                Text("管理")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var readingBlock: some View {
        VStack(spacing: 6) {
            if let last {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    metric(value: last.systolic, caption: "高压 (mmHg)")
                    divider
                    metric(value: last.diastolic, caption: "低压 (mmHg)")
                    divider
                    metric(value: last.pulse, caption: "脉率 (次/分钟)")
                }
                Text("最近一次测量：\(last.measuredAt.formatted(date: .numeric, time: .standard))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if last.irregularHeartbeat {
                    Text("设备提示心律不齐，仅供参考")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            } else {
                Text("还没有测量记录")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .padding(.vertical, 8)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.secondary.opacity(0.25))
            .frame(width: 0.5, height: 44)
    }

    private func metric(value: Int, caption: String) -> some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(.system(size: 56, weight: .light, design: .rounded))
                .monospacedDigit()
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var primaryButton: some View {
        Button {
            if app.isPaired {
                measuring = true
            } else {
                showingPairing = true
            }
        } label: {
            Text(app.isPaired ? "开始测量" : "绑定血压计")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .background(Color.teal, in: RoundedRectangle(cornerRadius: 16))
                .foregroundStyle(.white)
        }
    }

    @MainActor
    private func handle(_ measurement: BPX1Measurement) {
        guard let person else { return }
        measuring = false
        Task { @MainActor in
            let (reading, outcome) = await app.record(measurement, for: person)
            result = ResultPayload(measurement: measurement, reading: reading, outcome: outcome)
        }
    }
}

struct ResultPayload: Identifiable {
    let id = UUID()
    let measurement: BPX1Measurement
    let reading: Reading
    let outcome: AppState.HealthOutcome
}

extension Color {
    init(hex: String) {
        var value = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        if value.count == 3 { value = value.map { "\($0)\($0)" }.joined() }
        var number: UInt64 = 0
        Scanner(string: value).scanHexInt64(&number)
        self.init(
            red: Double((number >> 16) & 0xFF) / 255,
            green: Double((number >> 8) & 0xFF) / 255,
            blue: Double(number & 0xFF) / 255
        )
    }
}
