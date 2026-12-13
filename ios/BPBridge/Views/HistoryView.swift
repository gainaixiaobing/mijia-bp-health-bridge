import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var app: AppState
    @State private var filter: UUID?
    @State private var shareURL: URL?

    private var list: [Reading] { app.readings(for: filter) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip(title: "全部", id: nil)
                    ForEach(app.people) { person in
                        chip(title: person.name, id: person.id)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }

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
        }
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

    private func chip(title: String, id: UUID?) -> some View {
        Button {
            filter = id
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    (filter == id ? Color.teal : Color(.secondarySystemBackground)),
                    in: Capsule()
                )
                .foregroundStyle(filter == id ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    private func row(_ reading: Reading) -> some View {
        HStack(spacing: 12) {
            if let person = app.people.first(where: { $0.id == reading.personID }) {
                Circle()
                    .fill(Color(hex: person.colorHex))
                    .frame(width: 8, height: 8)
                Text(person.name)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(width: 48, alignment: .leading)
            }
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
