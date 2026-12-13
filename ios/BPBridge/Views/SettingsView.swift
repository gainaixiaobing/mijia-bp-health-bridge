import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var app: AppState
    @State private var showingPairing = false
    @State private var confirmingUnpair = false
    @State private var confirmingClear = false
    @State private var shareURL: URL?
    @State private var sampleMessage: String?

    var body: some View {
        Form {
            Section("设备") {
                LabeledContent("状态", value: app.deviceLabel)
                Button("重新扫码绑定") { showingPairing = true }
                Button("解除绑定", role: .destructive) { confirmingUnpair = true }
            }

            Section {
                LabeledContent("蓝牙", value: BLEScanner.describe(app.scanner.state))
                LabeledContent("Apple 健康", value: app.healthStatus)
                if app.healthStatus != "已授权", HealthKitWriter.isAvailable {
                    Button("去系统设置授权") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
            } header: {
                Text("权限")
            } footer: {
                Text("Apple 健康只写入「血压」和「心率」，读取仅用于确认授权状态。")
            }

            Section("数据") {
                if let shareURL {
                    ShareLink(item: shareURL) { Text("导出全部记录（CSV）") }
                }
                Button("清除全部记录", role: .destructive) { confirmingClear = true }
            }

            #if DEBUG
            Section {
                Button("写入一条测试读数（122/78/70）") {
                    Task { sampleMessage = await app.injectSample() }
                }
                if let sampleMessage {
                    Text(sampleMessage).font(.footnote).foregroundStyle(.secondary)
                }
            } header: {
                Text("开发自测")
            } footer: {
                Text("仅 Debug 版可见：用来验证结果页与 Apple 健康写入，不依赖血压计。")
            }
            #endif

            Section("关于") {
                LabeledContent("版本", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1")
                Text("非官方项目，与小米、iHealth 无关联；仅用于读取本人自有设备的蓝牙广播。数据只留在这台手机和「健康」里。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPairing) { PairingView() }
        .onAppear { shareURL = app.exportCSV() }
        .confirmationDialog("解除绑定后会删掉本机的设备密钥，历史记录保留。", isPresented: $confirmingUnpair, titleVisibility: .visible) {
            Button("解除绑定", role: .destructive) { app.unpair() }
            Button("取消", role: .cancel) {}
        }
        .confirmationDialog("清除全部记录？Apple 健康里已写入的数据需要去健康 App 单独删除。", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("全部清除", role: .destructive) {
                app.clearReadings(for: nil)
                shareURL = app.exportCSV()
            }
            Button("取消", role: .cancel) {}
        }
    }
}
