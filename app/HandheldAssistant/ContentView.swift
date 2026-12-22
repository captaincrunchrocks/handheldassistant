import SwiftUI

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var newTask = ""

    var body: some View {
        TabView {
            NavigationStack { todayList.navigationTitle("Today") }
                .tabItem { Label("Today", systemImage: "checklist") }
            NavigationStack { meetingList.navigationTitle("Meetings") }
                .tabItem { Label("Meetings", systemImage: "waveform") }
            NavigationStack { settings.navigationTitle("Device") }
                .tabItem { Label("Device", systemImage: "rectangle.on.rectangle") }
        }
        .refreshable { await model.refresh() }
    }

    private var todayList: some View {
        List {
            Section {
                HStack {
                    TextField("Add a task", text: $newTask)
                    Button("Add") {
                        let t = newTask; newTask = ""
                        Task { try? await model.hub?.addTask(t); await model.refresh() }
                    }.disabled(newTask.isEmpty)
                }
            }
            Section("Calendar") {
                ForEach(model.events.sorted { $0.start < $1.start }) { e in
                    VStack(alignment: .leading) {
                        Text(e.title)
                        Text(e.start.replacingOccurrences(of: "T", with: " ")).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section("Tasks") {
                ForEach(model.tasks.filter { !$0.done }.sorted { ($0.due.isEmpty ? "~" : $0.due) < ($1.due.isEmpty ? "~" : $1.due) }) { t in
                    HStack {
                        Button { Task { try? await model.hub?.setDone(t.id, true); await model.refresh() } } label: {
                            Image(systemName: "square")
                        }.buttonStyle(.plain)
                        VStack(alignment: .leading) {
                            Text(t.title)
                            if !t.due.isEmpty { Text(t.due).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        if t.source == "claude" { Image(systemName: "sparkles").foregroundStyle(.secondary) }
                    }
                }
            }
        }
    }

    private var meetingList: some View {
        List(model.meetings.sorted { $0.startedAt > $1.startedAt }) { m in
            VStack(alignment: .leading, spacing: 6) {
                Text(m.title.isEmpty ? "Meeting" : m.title).font(.headline)
                Text(m.summary).font(.subheadline)
                ForEach(m.decisions, id: \.self) { Text("• \($0)").font(.caption) }
            }
        }
    }

    private var settings: some View {
        Form {
            DisplaySection(display: model.display)
            Section("Hub") {
                TextField("Hub URL", text: $model.hubURL).textInputAutocapitalization(.never)
                SecureField("Token", text: $model.hubToken)
                Toggle("Transcribe on the hub", isOn: $model.useHubSTT)
                Button("Save") { model.saveSettings(); Task { await model.refresh() } }
            }
            Section("Log") { ForEach(model.log, id: \.self) { Text($0).font(.caption) } }
        }
    }
}

/// Observes the BLE link directly (a nested ObservableObject doesn't refresh the parent view).
struct DisplaySection: View {
    @ObservedObject var display: DisplayLink
    var body: some View {
        Section("Display") {
            LabeledContent("EE04", value: display.connected ? "Connected" : "Searching…")
            LabeledContent("Status", value: display.lastStatus)
            Button(display.recording == .meeting ? "Stop meeting" : "Start meeting") {
                display.send(command: display.recording == .meeting ? "stop" : "start")
            }
        }
    }
}
