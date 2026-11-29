import Foundation

/// 提示词资产的固化 / 解锁 / 版本管理。
/// 固化后内容只读，AI 流程与普通编辑都无法改写；解锁后重新固化会追加快照。
public enum UDaAssetService {
    @discardableResult
    public static func freeze(_ asset: inout UDaAsset, note: String = "固化") -> UDaAssetVersion? {
        guard !asset.isFrozen else { return nil }
        let version = UDaAssetVersion(content: asset.content, note: note)
        asset.versions.append(version)
        asset.isFrozen = true
        asset.updatedAt = Date()
        return version
    }

    public static func unlock(_ asset: inout UDaAsset) {
        guard asset.isFrozen else { return }
        asset.isFrozen = false
        asset.updatedAt = Date()
    }

    /// 返回是否写入成功。固化状态下拒绝写入，从机制上防止 AI 或误操作改设定。
    @discardableResult
    public static func updateContent(_ asset: inout UDaAsset, newContent: String) -> Bool {
        guard !asset.isFrozen else { return false }
        guard asset.content != newContent else { return true }
        asset.content = newContent
        asset.updatedAt = Date()
        return true
    }

    @discardableResult
    public static func restore(_ asset: inout UDaAsset, versionID: UUID) -> Bool {
        guard !asset.isFrozen else { return false }
        guard let version = asset.versions.first(where: { $0.id == versionID }) else { return false }
        asset.content = version.content
        asset.updatedAt = Date()
        return true
    }

    public static func referenceCount(of asset: UDaAsset, in document: UDaProjectDocument) -> Int {
        var count = 0
        func scan(_ text: String) {
            let refs = UDaPromptComposer.extractAssetReferences(from: text)
            count += refs.filter { ref in
                if let id = UUID(uuidString: ref) { return id == asset.id }
                return ref.caseInsensitiveCompare(asset.title) == .orderedSame
            }.count
        }
        scan(document.project.globalPrompt)
        for volume in document.project.volumes {
            scan(volume.prompt)
            scan(volume.outline)
            for part in volume.parts {
                scan(part.prompt)
                scan(part.summary)
                scan(part.outline)
                for chapter in part.chapters {
                    scan(chapter.prompt)
                    scan(chapter.summary)
                    scan(chapter.outline)
                    scan(chapter.content)
                }
            }
        }
        return count
    }
}
