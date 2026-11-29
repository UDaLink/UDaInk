import SwiftUI
import UDaInkPromptCore

public struct UDaProjectOverviewView: View {
    @EnvironmentObject private var app: UDaAppState

    public init() {}

    public var body: some View {
        if let document = app.document {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 28) {
                            UDaStat("\(document.project.volumes.count)", "卷")
                            UDaStat("\(document.project.volumes.reduce(0) { $0 + $1.parts.count })", "篇")
                            UDaStat("\(document.project.volumes.reduce(0) { $0 + $1.allChapters.count })", "章")
                            UDaStat("\(document.assets.count)", "提示词资产")
                            UDaStat("\(document.sessions.count)", "演绎室")
                            Spacer()
                            Button {
                                app.openTab(.taskTemplates)
                            } label: {
                                Label("任务模板", systemImage: "text.badge.checkmark")
                            }
                            .buttonStyle(.borderless)
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 12) {
                                field("书名") {
                                    TextField("书名", text: app.projectBinding(\.title))
                                        .textFieldStyle(.roundedBorder)
                                }
                                field("作者") {
                                    TextField("作者", text: app.projectBinding(\.author))
                                        .textFieldStyle(.roundedBorder)
                                }
    .frame(maxWidth: 160)
                            }
                            HStack(spacing: 12) {
                                field("题材") {
                                    TextField("仙侠 / 武侠 / 玄幻", text: app.projectBinding(\.genre))
                                        .textFieldStyle(.roundedBorder)
                                }
                                field("项目默认模型") {
                                    HStack(spacing: 6) {
                                        UDaModelPicker(
                                            selection: Binding(
                                                get: { document.project.defaultModelProfileID },
                                                set: { app.setProjectDefaultModel($0) }
                                            ),
                                            followLabel: "跟随应用默认"
                                        )
                                        Text("应用默认：\(app.modelName(app.settings.defaultModelID))")
                                            .font(.system(size: 9))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }

                        numberingSection(document: document)

                        UDaHairline()

                        HStack {
                            UDaSectionTitle("全局提示词")
                            Spacer()
                            Text("所有生成默认继承；可在生成面板单独关闭")
                                .font(.system(size: 9))
                                .foregroundStyle(.tertiary)
                            UDaAssetInsertMenu(label: "插入资产引用")
                        }

                        UDaTextEditor(text: app.projectBinding(\.globalPrompt), fontSize: 14)
                            .frame(minHeight: 280)
                            .background(UDaTheme.paper, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .strokeBorder(UDaTheme.hairline, lineWidth: 1)
                            )

                        HStack(spacing: 10) {
                            Text("可用变量：{{book.title}} {{book.author}} {{book.genre}}；资产引用：{{asset:资产标题}}")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                app.presentGeneration(
                                    task: .assetDraft,
                                    target: .newAsset(category: "AI 初稿"),
                                    suggestedTitle: "世界观设定",
                                    presetInstruction: "请生成一段世界观总设定，覆盖时代背景、修炼体系、主要势力与禁忌。"
                                )
                            } label: {
                                Label("AI 生成世界观资产", systemImage: "sparkles")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(24)
                }
            }
            .background(UDaTheme.paper)
        } else {
            ContentUnavailableView("尚未打开作品", systemImage: "book.closed")
        }
    }

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            content()
        }
    }

    private func numberingSection(document: UDaProjectDocument) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            UDaSectionTitle("编号方式")
            Picker("", selection: Binding(
                get: { document.project.numberingMode },
                set: { app.setNumberingMode($0) }
            )) {
                ForEach(UDaNumberingMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 260)
            Text(document.project.numberingMode.summary)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - 任务模板

public struct UDaTaskTemplatesView: View {
    @EnvironmentObject private var app: UDaAppState

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("任务模板")
                        .font(.system(size: 24, weight: .semibold, design: .serif))
                    Text("每个生成动作对应一条可直接改写的提示词模板。它们只是起点，不是固定流程；你可以随时改字、改模型、恢复默认。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                ForEach(UDaTaskKind.allCases) { kind in
                    templateCard(kind)
                }

                Text("变量：{{book.title}} {{book.author}} {{book.genre}} {{volume.index}} {{volume.title}} {{volume.displayTitle}} {{volume.outline}} {{part.index}} {{part.title}} {{part.displayTitle}} {{part.outline}} {{chapter.index}} {{chapter.title}} {{chapter.displayTitle}} {{chapter.outline}} {{chapter.content}} {{previous.chapter.tail}} {{user.input}} {{character.name}} {{character.persona}} {{scene}} {{transcript}} · 资产引用：{{asset:标题}}")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
                    .padding(.bottom, 12)
            }
            .padding(24)
        }
        .background(UDaTheme.paper)
    }

    private func templateCard(_ kind: UDaTaskKind) -> some View {
        let template = app.document?.project.taskTemplates.first(where: { $0.kind == kind })
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(template?.name ?? kind.displayName)
                    .font(.system(size: 13, weight: .semibold))
                UDaTag(kind.displayName)
                Spacer()

                HStack(spacing: 4) {
                    Text("模型")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    UDaModelPicker(
                        selection: Binding(
                            get: { app.document?.project.taskTemplates.first(where: { $0.kind == kind })?.modelProfileID },
                            set: { app.setTemplateModel(kind, profileID: $0) }
                        ),
                        followLabel: "任务级：跟随",
                        compact: true
                    )
                    .frame(width: 160)
                }

                Button("恢复默认") {
                    app.resetTemplate(kind)
                }
                .controlSize(.small)
                .buttonStyle(.borderless)
            }

            if kind.isRoleplayTask {
                Text("此模板用于演绎室，由导演与角色轮次调用。")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }

            UDaTextEditor(
                text: app.templateBinding(for: kind, keyPath: \.prompt),
                fontSize: 12,
                lineSpacing: 4
            )
            .frame(height: 150)
            .background(UDaTheme.paper, in: RoundedRectangle(cornerRadius: 7))
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(UDaTheme.hairline, lineWidth: 1)
            )
        }
        .padding(12)
        .background(UDaTheme.panel.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
    }
}
