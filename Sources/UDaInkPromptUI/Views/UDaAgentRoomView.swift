import SwiftUI
import UDaInkPromptCore

public struct UDaAgentRoomView: View {
    @EnvironmentObject private var app: UDaAppState
    private let sessionID: UUID

    @State private var running = false
    @State private var showingClear = false

    public init(sessionID: UUID) {
        self.sessionID = sessionID
    }

    public var body: some View {
        if let session = app.document?.session(with: sessionID) {
            VStack(spacing: 0) {
                header(session)
                Divider()
                sceneBlock
                Divider()
                transcriptBlock(session)
                Divider()
                controls(session)
            }
        } else {
            ContentUnavailableView("演绎室已不存在", systemImage: "theatermasks")
        }
    }

    private func header(_ session: UDaRoleplaySession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                TextField("演绎室名称", text: app.sessionBinding(sessionID, \.title))
                    .textFieldStyle(.plain)
                    .font(.system(size: 22, weight: .semibold, design: .serif))
                Spacer()
                UDaTag("\(session.characterAssetIDs.count) 角色", tint: .purple)
                if running {
                    ProgressView().controlSize(.small)
                }
            }

            HStack(spacing: 10) {
                Text("总控模型")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                UDaModelPicker(
                    selection: Binding(
                        get: { session.directorProfileID },
                        set: { app.setSessionDirector(sessionID, profileID: $0) }
                    ),
                    followLabel: "跟随应用默认",
                    compact: true
                )
                .frame(width: 210)

                Spacer()

                Menu {
                    let characters = (app.document?.assets ?? []).filter { $0.kind == .character }
                    if characters.isEmpty {
                        Text("先创建角色卡")
                    } else {
                        ForEach(characters) { asset in
                            Button {
                                app.toggleCharacter(asset.id, in: sessionID)
                            } label: {
                                if session.characterAssetIDs.contains(asset.id) {
                                    Label(asset.title, systemImage: "checkmark")
                                } else {
                                    Text(asset.title)
                                }
                            }
                        }
                    }
                } label: {
                    Label("添加/移除角色", systemImage: "person.2.badge.plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            if !session.characterAssetIDs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(session.characterAssetIDs, id: \.self) { id in
                            if let asset = app.document?.asset(with: id) {
                                HStack(spacing: 4) {
                                    Image(systemName: "person.fill")
                                        .font(.system(size: 8))
                                    Text(asset.character?.displayName ?? asset.title)
                                        .font(.system(size: 10, weight: .medium))
                                    Button {
                                        app.toggleCharacter(id, in: sessionID)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 7, weight: .bold))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.purple.opacity(0.12), in: Capsule())
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var sceneBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                UDaSectionTitle("场景设定")
                Spacer()
                Text("会进入导演与每位角色的提示词")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }
            UDaTextEditor(text: app.sessionBinding(sessionID, \.scene), fontSize: 13)
                .frame(height: 84)
                .background(UDaTheme.panel.opacity(0.35), in: RoundedRectangle(cornerRadius: 7))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
    }

    private func transcriptBlock(_ session: UDaRoleplaySession) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if session.transcript.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "theatermasks")
                                .font(.system(size: 26))
                                .foregroundStyle(.tertiary)
                            Text("还没有开场。点「下一步」让总控导演先铺场景。")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36)
                    }

                    ForEach(session.transcript) { entry in
                        transcriptRow(entry)
                            .id(entry.id)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(18)
            }
            .background(UDaTheme.paper)
            .onChange(of: session.transcript.count) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
        }
    }

    private func transcriptRow(_ entry: UDaTranscriptEntry) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: entry.kind == .director ? "movieclapper" : "person.crop.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(entry.kind == .director ? Color.secondary : Color.purple)
                .frame(width: 18)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.speakerName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(entry.kind == .director ? Color.secondary : Color.purple)
                Text(entry.text)
                    .font(.system(size: 13, design: entry.kind == .director ? .serif : .default))
                    .foregroundStyle(entry.kind == .director ? Color.secondary : Color.primary)
                    .italic(entry.kind == .director)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(entry.kind == .director ? Color.secondary.opacity(0.06) : Color.purple.opacity(0.05))
        )
    }

    private func controls(_ session: UDaRoleplaySession) -> some View {
        HStack(spacing: 10) {
            Button {
                runStep()
            } label: {
                Label("下一步：\(app.nextRoleplaySpeakerName(sessionID: sessionID))", systemImage: "play.fill")
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.purple)
            .disabled(running || session.characterAssetIDs.isEmpty)

            Button {
                runRound()
            } label: {
                Label("自动一轮", systemImage: "forward.fill")
            }
            .buttonStyle(.bordered)
            .disabled(running || session.characterAssetIDs.isEmpty)

            Spacer()

            Menu {
                let volumes = app.document?.project.volumes ?? []
                if volumes.allSatisfy({ $0.allChapters.isEmpty }) {
                    Text("没有章节")
                } else {
                    ForEach(volumes) { volume in
                        ForEach(volume.parts) { part in
                            ForEach(part.chapters) { chapter in
                                Button("\(app.numbering?.displayTitle(for: volume) ?? volume.title) · \(app.numbering?.displayTitle(for: part) ?? part.title) · \(app.numbering?.displayTitle(for: chapter) ?? chapter.title)") {
                                    app.appendTranscriptToChapter(sessionID: sessionID, chapterID: chapter.id)
                                }
                            }
                        }
                    }
                }
            } label: {
                Label("插入章节", systemImage: "text.append")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(session.transcript.isEmpty)

            Button {
                showingClear = true
            } label: {
                Label("清空记录", systemImage: "trash")
            }
            .buttonStyle(.borderless)
            .disabled(session.transcript.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(UDaTheme.panel.opacity(0.55))
        .confirmationDialog("清空这个演绎室的全部记录？", isPresented: $showingClear) {
            Button("清空", role: .destructive) {
                app.clearTranscript(sessionID: sessionID)
            }
            Button("取消", role: .cancel) {}
        }
    }

    private func runStep() {
        guard !running else { return }
        running = true
        Task {
            do {
                try await app.runRoleplayStep(sessionID: sessionID)
            } catch {
                app.errorMessage = error.localizedDescription
            }
            running = false
        }
    }

    private func runRound() {
        guard !running else { return }
        running = true
        Task {
            do {
                try await app.runRoleplayRound(sessionID: sessionID)
            } catch {
                app.errorMessage = error.localizedDescription
            }
            running = false
        }
    }
}
