import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var app: AppState
    @State private var shareURL: URL?

    private var list: [Reading] { app.readings.sorted { $0.measuredAt > $1.measuredAt } }

    var body: some View {
        List {
            if list.isEmpty {
                Text("还没有记录")
                    .foregroundStyle(.secondary)
            }
            ForEach(list) { reading in
                row(reading)
                    .swipeActions {
                        Button(role: .destructive) {
                            app.delete(reading)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
            }
        }
        .listStyle(.plain)
        .navigationTitle("历史记录")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let shareURL {
                    ShareLink(item: shareURL) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
        .onAppear { shareURL = app.exportCSV() }
        .safeAreaInset(edge: .bottom) {
            Text("参考范围提示仅供参考，不构成诊断。")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .background(.bar)
        }
    }

    private func row(_ reading: Reading) -> some View {
        HStack(spacing: 12) {
            Text("\(reading.systolic)/\(reading.diastolic)")
                .font(.headline.monospacedDigit())
            Text("❤︎ \(reading.pulse)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(reading.measuredAt.formatted(date: .numeric, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
