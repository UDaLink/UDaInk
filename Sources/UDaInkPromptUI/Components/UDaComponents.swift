import SwiftUI
import AppKit
import UDaInkPromptCore

public enum UDaTheme {
    public static let accent = Color(red: 0.20, green: 0.34, blue: 0.48)
    public static let accentSoft = Color(red: 0.20, green: 0.34, blue: 0.48).opacity(0.12)
    public static let paper = Color(nsColor: .textBackgroundColor)
    public static let panel = Color(nsColor: .controlBackgroundColor)
    public static let hairline = Color.primary.opacity(0.08)
}

// MARK: - 编辑器

@MainActor
public enum UDaEditorRegistry {
    public static weak var lastActive: NSTextView?
}

@MainActor
private final class UDaTextScrollView: NSScrollView {
    override func layout() {
        super.layout()
        synchronizeDocumentWidth()
    }

    func synchronizeDocumentWidth() {
        guard let textView = documentView as? NSTextView,
              let container = textView.textContainer else { return }
        let width = contentView.bounds.width
        guard width > 0 else { return }

        var changed = false
        var frame = textView.frame
        if abs(frame.size.width - width) > 0.5 {
            frame.size.width = width
            changed = true
        }
        if abs(container.containerSize.width - width) > 0.5 {
            container.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
            changed = true
        }
        guard changed else { return }

        textView.layoutManager?.ensureLayout(for: container)
        let usedHeight = textView.layoutManager?.usedRect(for: container).height ?? 0
        let minimumHeight = max(
            contentView.bounds.height,
            ceil(usedHeight + textView.textContainerInset.height * 2)
        )
        if frame.size.height < minimumHeight {
            frame.size.height = minimumHeight
        }
        textView.frame = frame
    }
}

public struct UDaTextEditor: NSViewRepresentable {
    @Binding private var text: String
    private var isEditable: Bool
    private var fontSize: CGFloat
    private var lineSpacing: CGFloat

    public init(
        text: Binding<String>,
        isEditable: Bool = true,
        fontSize: CGFloat = 15,
        lineSpacing: CGFloat = 5
    ) {
        self._text = text
        self.isEditable = isEditable
        self.fontSize = fontSize
        self.lineSpacing = lineSpacing
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeNSView(context: Context) -> NSScrollView {
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 200))
        configure(textView)
        textView.delegate = context.coordinator
        textView.string = text
        applyAttributes(to: textView)
        context.coordinator.textView = textView
        UDaEditorRegistry.lastActive = textView

        let scrollView = UDaTextScrollView()
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.documentView = textView
        scrollView.synchronizeDocumentWidth()
        return scrollView
    }

    public func updateNSView(_ scrollView: NSScrollView, context: Context) {
        // SwiftUI 会复用 NSView，但不会自动把 Coordinator 的 parent 换成新值。
        // 章编辑器在“正文 / 章大纲”之间切换时，若不更新 parent，
        // 输入会被写回第一次绑定的字段，表现为后两个分页无法编辑。
        context.coordinator.parent = self
        guard let textView = context.coordinator.textView else { return }
        textView.isEditable = isEditable

        // 正在编辑时，NSTextView 才是文本的权威来源。
        // SwiftUI 的 Binding 更新可能比快速连续输入慢一拍；此时如果用旧的 text
        // 回写 textView，会表现为掉字、光标跳动或输入无效。
        // 外部文本变化（例如切换资产、AI 采用）会在编辑器失焦后再同步进来。
        let isEditing = textView.window?.firstResponder === textView
        if !isEditing, textView.string != text {
            let selected = textView.selectedRange()
            textView.string = text
            applyAttributes(to: textView)
            let safeLocation = min(selected.location, (text as NSString).length)
            textView.setSelectedRange(NSRange(location: safeLocation, length: 0))
        }
        (scrollView as? UDaTextScrollView)?.synchronizeDocumentWidth()
    }

    private func configure(_ textView: NSTextView) {
        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.allowsUndo = true
        textView.textContainerInset = NSSize(width: 18, height: 18)
        textView.isEditable = isEditable
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.font = .systemFont(ofSize: fontSize)
    }

    private func applyAttributes(to textView: NSTextView) {
        guard let storage = textView.textStorage else { return }
        let fullRange = NSRange(location: 0, length: storage.length)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        paragraph.paragraphSpacing = lineSpacing
        storage.addAttributes(
            [
                .font: NSFont.systemFont(ofSize: fontSize),
                .paragraphStyle: paragraph,
                .foregroundColor: NSColor.textColor
            ],
            range: fullRange
        )
        textView.typingAttributes = [
            .font: NSFont.systemFont(ofSize: fontSize),
            .paragraphStyle: paragraph,
            .foregroundColor: NSColor.textColor
        ]
    }

    public final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: UDaTextEditor
        weak var textView: NSTextView?

        init(parent: UDaTextEditor) {
            self.parent = parent
        }

        public func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            parent.text = textView.string
        }

        public func textDidBeginEditing(_ notification: Notification) {
            if let textView { UDaEditorRegistry.lastActive = textView }
        }

        public func textViewDidChangeSelection(_ notification: Notification) {
            if let textView, textView.window?.firstResponder === textView {
                UDaEditorRegistry.lastActive = textView
            }
        }
    }
}

// MARK: - 通用小组件

public struct UDaSectionTitle: View {
    private var text: String
    public init(_ text: String) { self.text = text }

    public var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .kerning(0.6)
    }
}

public struct UDaTag: View {
    private var text: String
    private var tint: Color
    public init(_ text: String, tint: Color = UDaTheme.accent) {
        self.text = text
        self.tint = tint
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.12), in: Capsule())
            .foregroundStyle(tint)
    }
}

public struct UDaModelPicker: View {
    @EnvironmentObject private var app: UDaAppState
    @Binding private var selection: UUID?
    private var followLabel: String
    private var compact: Bool

    public init(selection: Binding<UUID?>, followLabel: String = "跟随上级", compact: Bool = false) {
        self._selection = selection
        self.followLabel = followLabel
        self.compact = compact
    }

    public var body: some View {
        Picker("", selection: $selection) {
            Text(followLabel).tag(Optional<UUID>.none)
            ForEach(app.settings.models) { model in
                Text(modelLabel(model)).tag(Optional(model.id))
            }
        }
        .labelsHidden()
        .controlSize(compact ? .small : .regular)
    }

    private func modelLabel(_ model: UDaModelProfile) -> String {
        if let provider = app.settings.provider(for: model) {
            return "\(model.name) · \(provider.name)"
        }
        return model.name
    }
}

public struct UDaStat: View {
    private var value: String
    private var label: String
    public init(_ value: String, _ label: String) {
        self.value = value
        self.label = label
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 17, weight: .semibold, design: .rounded))
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }
}

public struct UDaHairline: View {
    public init() {}
    public var body: some View {
        Rectangle().fill(UDaTheme.hairline).frame(height: 1)
    }
}
