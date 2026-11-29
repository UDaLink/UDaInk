import XCTest
@testable import UDaInkPromptCore

final class UDaExampleBuilderTests: XCTestCase {
    func testBuildExampleProject() throws {
        // 测试不能在仓库里重写 Examples 固定夹具；每次在临时目录生成一份。
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("UDaExample-\(UUID().uuidString).udaink", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: url) }

        var document = try UDaProjectStore.create(at: url, title: "青云问道", author: "示例作者", genre: "仙侠")

        document.project.globalPrompt = UDaTaskDefaults.globalPrompt + "\n\n本作基调：古典仙侠，重意境与人物弧光，不追求无脑爽感。"

        var volume = document.project.volumes[0]
        volume.title = "第一卷 · 山门风雪"
        volume.outline = """
        少年林惊鸿因故乡遭妖祸，独自上青云山求道。外门试炼中他因灵根斑驳被轻视，却在一场雪夜护山中显露剑心。
        本卷核心冲突：入门资格与自我怀疑；结尾以宗门大比前夕的密林异动收束。
        """
        volume.prompt = "本卷节奏偏慢，重氛围与师徒关系；每章结尾留一个悬念。"

        var chapter1 = volume.parts[0].chapters[0]
        chapter1.title = "第一章 · 山门风雪"
        chapter1.outline = "林惊鸿抵达青云山，雪夜守山门，初遇沈砚。"
        chapter1.content = """
        青云山的路，是从云里长出来的。

        林惊鸿走到半山腰时，雪已经落了三寸。他背上的旧剑鞘被风吹得发凉，像一条冻僵的蛇。山门前的石灯亮着，火光在雪里缩成一小团，照见两个守门弟子。

        “求道的？”年纪小些的弟子抬眼看他，目光在他破旧的靴子上停了一瞬。

        “是。”

        “灵根测过了？”

        “没有。”

        小弟子笑了笑，笑意很浅。他抬手指向石灯后的长阶：“往上走。走到灯照不到的地方，再走三百级。有人会问你。”
        """
        chapter1.status = .done

        var chapter2 = UDaChapter(title: "第二章 · 试剑台")
        chapter2.outline = "外门试炼开启，林惊鸿以残剑应对，被执事注意到。"
        chapter2.status = .outlining

        var chapter3 = UDaChapter(title: "第三章 · 雪夜密林")
        chapter3.outline = "后山异动，沈砚与林惊鸿第一次并肩。"

        volume.parts = [UDaPart(title: "第1篇", chapters: [chapter1, chapter2, chapter3])]
        document.project.volumes = [volume]

        var realmAsset = UDaAsset(
            title: "境界体系",
            category: "世界观",
            content: """
            本作修炼境界（由低到高）：
            1. 引气：感应天地灵气，寿元约百岁。
            2. 筑基：灵气化液，可御轻器，寿元二百。
            3. 金丹：结成道果，御空飞行，寿元五百，可为一宗长老。
            4. 元婴：神识外放，肉身可重塑，寿元一千。
            5. 化神：一念动山河，需渡心劫。
            越级战斗极难，最多容许主角借剑阵越一小阶。
            """
        )
        UDaAssetService.freeze(&realmAsset, note: "示例设定，演示固化")

        var heroAsset = UDaAsset(
            title: "林惊鸿",
            category: "人物",
            kind: .character,
            content: """
            十七岁，来自青州林氏旁支。灵根斑驳，却天生剑心通明。
            性格：寡言、执拗，对“道”有近乎笨拙的认真；害怕被抛下，但不肯承认。
            口癖：回答常用短句；紧张时会握住剑鞘末端。
            当前境界：引气三层。
            人物弧光：从“想证明自己”走向“知道自己为何执剑”。
            """,
            character: UDaCharacterProfile(displayName: "林惊鸿", modelProfileID: UDaDefaultCatalog.deepSeekFlashModelID)
        )
        UDaAssetService.freeze(&heroAsset, note: "角色定稿")

        let mentorAsset = UDaAsset(
            title: "沈砚",
            category: "人物",
            kind: .character,
            content: """
            青云宗内门首徒，二十岁，筑基巅峰。表面冷淡，实则护短。
            说话简短，习惯用反问压人；剑法走“守”字一路。
            """,
            character: UDaCharacterProfile(displayName: "沈砚", modelProfileID: UDaDefaultCatalog.deepSeekProModelID)
        )

        let sectAsset = UDaAsset(
            title: "青云宗",
            category: "势力",
            content: """
            东境第一剑宗，山门立在青云山脊。宗主闭关百年，由三位长老共治。
            门规：同门不得以境界压人；外门弟子每月需守山三日。
            """
        )

        document.assets = [realmAsset, heroAsset, mentorAsset, sectAsset]

        document.sessions = [
            UDaRoleplaySession(
                title: "山门夜谈",
                scene: "青云山外门石灯下，雪未停。林惊鸿刚走完长阶，沈砚提剑站在灯影之外。",
                directorProfileID: nil,
                characterAssetIDs: [heroAsset.id, mentorAsset.id],
                transcript: [
                    UDaTranscriptEntry(kind: .director, speakerName: "导演", text: "雪落在石灯上，发出细碎的声响。沈砚的剑没有出鞘，剑穗却被风扬起。"),
                    UDaTranscriptEntry(kind: .character, speakerName: "林惊鸿", text: "……师兄。", characterAssetID: heroAsset.id),
                    UDaTranscriptEntry(kind: .character, speakerName: "沈砚", text: "灵根斑驳，也敢上山？", characterAssetID: mentorAsset.id)
                ]
            )
        ]

        try UDaProjectStore.save(document, to: url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.appendingPathComponent("project.json").path))
    }
}
