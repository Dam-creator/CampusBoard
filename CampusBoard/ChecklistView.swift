import SwiftUI

extension TaskStore {
    var pending: [CampusTask] {
        tasks.filter { !$0.isComplete }.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    func toggle(_ task: CampusTask) {
        var updated = task
        updated.isComplete.toggle()
        save(updated)
    }
}

func taskDueTag(_ date: Date) -> String {
    let days = CampusTime.days(to: date)
    return days == 0 ? "今" : days < 0 ? "逾\(-days)d" : "\(days)d"
}

struct ChecklistView: View {
    @EnvironmentObject private var taskStore: TaskStore
    @Environment(\.colorScheme) private var scheme
    @State private var editingTask: CampusTask?
    @State private var draft = ""
    @FocusState private var focused: Bool

    private func addTask() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            editingTask = CampusTask(sourceKind: .manual)
        } else {
            taskStore.save(CampusTask(title: text, sourceKind: .manual))
            draft = ""
        }
        focused = false
    }

    var body: some View {
        let pending = taskStore.pending
        let completed = taskStore.tasks.filter(\.isComplete)
        VStack(spacing: 12) {
            CampusHeader(title: "待办清单", eyebrow: "TASKS · 待完成 \(pending.count) · 已完成 \(completed.count)") {
                Button { editingTask = CampusTask(sourceKind: .manual) } label: { CampusRoundIcon(icon: "calendar.badge.plus") }
                    .buttonStyle(.plain).accessibilityLabel("添加带截止时间的待办")
            }
            HStack {
                TextField("快速添加待办", text: $draft).font(.body).focused($focused)
                    .submitLabel(.done).onSubmit(addTask).padding(.leading, 12)
                Button(action: addTask) {
                    Image(systemName: "plus").font(.headline).frame(width: 38, height: 38)
                        .foregroundStyle(CampusPalette.pillInk(scheme)).background(CampusPalette.pillFill(scheme), in: Circle())
                }.buttonStyle(.plain).accessibilityLabel("添加待办")
            }.glassCard(8)
            List {
                if taskStore.tasks.isEmpty {
                    ContentUnavailableView("还没有待办", systemImage: "checklist", description: Text("输入事项后按回车，或从课表和资讯加入待办。"))
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
                taskRows("未完成", pending)
                taskRows("已完成", completed)
            }.listStyle(.plain).scrollContentBackground(.hidden).scrollDismissesKeyboard(.interactively)
                .contentMargins(.bottom, 26, for: .scrollContent)
        }
        .padding(.horizontal, 16).padding(.top, 10).campusRoot()
        .sheet(item: $editingTask) { task in
            TaskEditor(task: task, isNew: task.title.isEmpty, save: taskStore.save)
        }
    }

    @ViewBuilder private func taskRows(_ title: String, _ rows: [CampusTask]) -> some View {
        if !rows.isEmpty {
            CampusEyebrow(text: "\(title) · \(rows.count)")
                .listRowInsets(EdgeInsets(top: 12, leading: 4, bottom: 8, trailing: 0))
                .listRowSeparator(.hidden).listRowBackground(Color.clear)
            ForEach(rows) { task in
                let first = task.id == rows.first?.id
                let last = task.id == rows.last?.id
                HStack(spacing: 2) {
                    Button { taskStore.toggle(task) } label: {
                        Image(systemName: task.isComplete ? "checkmark.circle.fill" : "circle")
                            .font(.title3).frame(width: 44, height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(task.isComplete ? "标为未完成" : "标为已完成")
                    Button { editingTask = task } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(task.title).font(.system(size: 16, weight: .semibold)).strikethrough(task.isComplete)
                                    .foregroundStyle(task.isComplete ? CampusPalette.muted(scheme) : CampusPalette.ink(scheme))
                                let meta = [task.sourceLabel, task.dueDate.map { CampusTime.format($0, "M.d HH:mm") }]
                                    .compactMap { $0 }.joined(separator: " · ")
                                if !meta.isEmpty { Text(meta).font(.footnote.monospacedDigit()).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if let date = task.dueDate, !task.isComplete {
                                CampusChip(text: taskDueTag(date), active: CampusTime.days(to: date) <= 0, small: true)
                                    .monospacedDigit()
                            }
                        }.frame(minHeight: 48).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                .padding(.vertical, 9).padding(.trailing, 15)
                .overlay(alignment: .bottom) { if !last { CampusHairline().padding(.horizontal, 14) } }
                .listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
                .listRowBackground(
                    UnevenRoundedRectangle(topLeadingRadius: first ? 22 : 0, bottomLeadingRadius: last ? 22 : 0,
                                           bottomTrailingRadius: last ? 22 : 0, topTrailingRadius: first ? 22 : 0)
                        .fill(.ultraThinMaterial)
                        .overlay {
                            UnevenRoundedRectangle(topLeadingRadius: first ? 22 : 0, bottomLeadingRadius: last ? 22 : 0,
                                                   bottomTrailingRadius: last ? 22 : 0, topTrailingRadius: first ? 22 : 0)
                                .fill(CampusPalette.surface(scheme).opacity(scheme == .dark ? 0.62 : 0.72))
                        }
                )
                .swipeActions { Button("删除", role: .destructive) { taskStore.delete(task) }.tint(.gray) }
                .accessibilityAction(named: Text("删除")) { taskStore.delete(task) }
            }
        }
    }
}

private struct TaskEditor: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var titleFocused: Bool
    @State var task: CampusTask
    let isNew: Bool
    let save: (CampusTask) -> Void

    private var trimmedTitle: String {
        task.title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("事项名称", text: $task.title)
                    .focused($titleFocused)

                TextField("备注",text:Binding(get:{ task.note ?? "" },set:{ task.note = $0 }),axis:.vertical)
                if let url = secureLink(task.sourceURL) { Link("打开原文",destination:url) }

                Toggle("设置截止日期", isOn: Binding {
                    task.dueDate != nil
                } set: { enabled in
                    task.dueDate = enabled ? CampusTime.calendar.startOfDay(for: .now) : nil
                })

                if task.dueDate != nil {
                    DatePicker("截止日期", selection: Binding {
                        task.dueDate ?? .now
                    } set: { task.dueDate = $0 }, displayedComponents: [.date,.hourAndMinute])
                }
            }
            .scrollContentBackground(.hidden)
            .background { CampusBackdrop() }
            .navigationTitle(isNew ? "新增待办" : "编辑待办")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        task.title = trimmedTitle
                        save(task)
                        dismiss()
                    }
                    .disabled(trimmedTitle.isEmpty)
                }
            }
            .onAppear { titleFocused = isNew }
        }
    }
}

