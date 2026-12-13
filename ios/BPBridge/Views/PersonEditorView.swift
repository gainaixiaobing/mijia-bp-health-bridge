import SwiftUI

struct PersonEditorView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var newName = ""
    @State private var renameTarget: Person?
    @State private var renameText = ""
    @State private var deleteTarget: Person?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(app.people) { person in
                        HStack(spacing: 12) {
                            Circle()
                                .fill(Color(hex: person.colorHex))
                                .frame(width: 32, height: 32)
                                .overlay(Text(person.initial).font(.subheadline).foregroundStyle(.white))
                            Text(person.name)
                            if person.isOwner {
                                Text("机主")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.teal.opacity(0.15), in: Capsule())
                                    .foregroundStyle(.teal)
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            renameTarget = person
                            renameText = person.name
                        }
                        .contextMenu {
                            Button("设为机主（其数据写入健康）") { app.makeOwner(person) }
                            Button("改名") {
                                renameTarget = person
                                renameText = person.name
                            }
                            Button("删除", role: .destructive) { deleteTarget = person }
                        }
                        .swipeActions {
                            Button(role: .destructive) { deleteTarget = person } label: {
                                Label("删除", systemImage: "trash")
                            }
                            Button {
                                app.makeOwner(person)
                            } label: {
                                Label("设为机主", systemImage: "person.crop.circle.badge.checkmark")
                            }
                        }
                    }
                } footer: {
                    Text("只有「机主」的记录会写入 Apple 健康；其他人的记录只保存在本机。Apple 健康没有家庭成员维度，混写会把不同人的血压画成一条曲线。")
                }

                Section("新增人员") {
                    HStack {
                        TextField("姓名（最多 4 字）", text: $newName)
                        Button("添加") {
                            app.addPerson(name: newName)
                            newName = ""
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .navigationTitle("人员")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .alert("改名", isPresented: Binding(
                get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } }
            )) {
                TextField("姓名", text: $renameText)
                Button("保存") {
                    if let target = renameTarget { app.rename(target, to: renameText) }
                    renameTarget = nil
                }
                Button("取消", role: .cancel) { renameTarget = nil }
            }
            .confirmationDialog(
                "删除「\(deleteTarget?.name ?? "")」？",
                isPresented: Binding(
                    get: { deleteTarget != nil },
                    set: { if !$0 { deleteTarget = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("删除人员和他的记录", role: .destructive) {
                    if let target = deleteTarget { app.delete(target, removeReadings: true) }
                    deleteTarget = nil
                }
                Button("只删除人员，保留记录") {
                    if let target = deleteTarget { app.delete(target, removeReadings: false) }
                    deleteTarget = nil
                }
                Button("取消", role: .cancel) { deleteTarget = nil }
            }
        }
    }
}
