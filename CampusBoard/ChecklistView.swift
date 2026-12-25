import SwiftUI

struct ChecklistView: View {
    @EnvironmentObject private var taskStore: TaskStore
    @State private var editingTask: CampusTask?
    private var tasks: [CampusTask] { taskStore.tasks }

    private var openTasks: [CampusTask] {
        tasks.filter { !$0.isComplete }.sorted {
            ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture)
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            CampusHeader(title: "待办清单", eyebrow: "TASKS & DDL") {
                if !tasks.isEmpty {
                    Button(action: addTask) { CampusRoundIcon(icon: "plus") }
                        .buttonStyle(.plain)
                        .accessibilityLabel("新增待办")
                }
            }
            .padding(.horizontal, 16)

            HStack {
                CampusChip(text:"待完成 \(openTasks.count)",active:true)
                CampusChip(text:"已完成 \(tasks.count - openTasks.count)")
                Spacer()
                CampusChip(text:"共 \(tasks.count) 项")
            }.padding(.horizontal,16)

            if tasks.isEmpty {
                ScrollView {
                    emptyState.padding(.horizontal, 16).padding(.vertical, 3)
                }
            } else {
                taskList
            }
        }
        .padding(.top, 10)
        .background { CampusBackdrop() }
        .sheet(item: $editingTask) { task in
            TaskEditor(task: task, isNew: task.title.isEmpty, save: taskStore.save)
        }
    }

    private var taskList: some View {
        List {
            let pending = openTasks
            if !pending.isEmpty {
                Section {
                    taskRows(pending)
                } header: {
                    sectionTitle("未完成", count: pending.count)
                }
            }
            let completed = tasks.filter(\.isComplete)
            if !completed.isEmpty {
                Section {
                    taskRows(completed)
                } header: {
                    sectionTitle("已完成", count: completed.count)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private var emptyState: some View {
        VStack(spacing: 13) {
            Image(systemName: "checklist")
                .font(.system(size: 33, weight: .light))
                .frame(width: 76, height: 76)
                .background { CampusGlass(radius: 27, raised: true) }
                .accessibilityHidden(true)

            Text("还没有待办").font(.title2.bold())
            Text("把活动报名和提交截止日期记在这里。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button(action: addTask) { Label("新增待办", systemImage: "plus") }
                .buttonStyle(CampusActionStyle())
                .padding(.top, 7)
        }
        .padding(24)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity)
        .background { CampusGlass(radius: 24) }
    }

    private func sectionTitle(_ title: String, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.headline)
            Text(count, format: .number)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func taskRows(_ rows: [CampusTask]) -> some View {
        ForEach(rows) { task in
            HStack(spacing: 8) {
                Button {
                    var updated = task
                    updated.isComplete.toggle()
                    taskStore.save(updated)
                } label: {
                    Image(systemName: task.isComplete ? "checkmark.circle.fill" : "circle")
                        .font(.title3.weight(.medium))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(task.isComplete ? "标为未完成" : "标为已完成")

                Button {
                    editingTask = task
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(task.title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(task.isComplete ? .secondary : .primary)
                            .strikethrough(task.isComplete)
                        if let label = task.sourceLabel {
                            Text(label).font(.caption).foregroundStyle(.secondary)
                        }
                        if let date = task.dueDate {
                            if !task.isComplete {
                                let n = CampusTime.days(to:date)
                                CampusChip(text:n < 0 ? "已逾期" : n == 0 ? "今天截止" : "剩 \(n) 天",active:n <= 0)
                            }
                            Label(date.formatted(.dateTime.year().month().day()), systemImage: "calendar")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 6)
            .padding(.trailing, 14)
            .background { CampusGlass(radius: 17, raised: !task.isComplete) }
            .listRowInsets(EdgeInsets(top: 4, leading: 14, bottom: 4, trailing: 14))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .swipeActions {
                Button("删除", role: .destructive) {
                    taskStore.delete(task)
                }
            }
            .accessibilityAction(named: Text("删除")) {
                taskStore.delete(task)
            }
        }
    }

    private func addTask() {
        editingTask = CampusTask(sourceKind:.manual)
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
