import Foundation

/// 首次创建项目时播种的任务模板。
/// 用户可以自由改写这些模板，它们只是起点，不是固定流程。
public enum UDaTaskDefaults {
    public static let globalPrompt = """
    你是一位资深的中文{{book.genre}}小说作家。创作时必须遵守：
    1. 严格遵循用户提供的世界观、境界体系、人物设定与已固化资产，不得擅自修改、增删核心设定。
    2. 保持文风统一、叙事连贯；人物言行必须符合其人设、当前境界与处境。
    3. 只输出被要求的内容，不解释、不总结、不添加创作说明。
    """

    /// v0.1.10 的章节目录默认文案。载入旧项目时只替换完全未被改写的旧默认。
    static let legacyChapterCatalogPrompt = """
    根据本卷大纲与全局设定，为本卷生成章节目录。
    要求：共约 {{user.input}} 章（若未指定则 12 章左右）。
    输出格式：每行一章，严格为「序号|章节标题|一句话梗概」。
    不要额外说明，不要空行，不要 Markdown 表格。
    """

    public static func templates() -> [UDaTaskTemplate] {
        [
            UDaTaskTemplate(
                kind: .assetDraft,
                name: "资产初稿",
                prompt: """
                你是小说设定策划。请生成一条可直接用于创作的「提示词资产」，内容为纯文本，不要解释、不要标题包装。
                主题与要求：{{user.input}}
                资产将作为固定设定被反复引用，请写得具体、稳定、可执行，避免模糊表达。只用中文输出。
                """
            ),
            UDaTaskTemplate(
                kind: .volumeOutline,
                name: "卷大纲",
                prompt: """
                你是{{book.genre}}长篇小说的策划编辑。请依据全局设定、已固化资产与卷定位，为{{volume.displayTitle}}生成卷大纲。
                卷定位：{{volume.displayTitle}}
                补充要求：{{user.input}}
                输出结构：
                1) 本卷核心冲突与主线目标；
                2) 分阶段剧情走向（按章节节奏）；
                3) 主要人物变化与关系推进；
                4) 关键伏笔与回收点；
                5) 本卷结尾钩子。
                只输出大纲正文，不要解释。
                """
            ),
            UDaTaskTemplate(
                kind: .partOutline,
                name: "篇大纲",
                prompt: """
                你是{{book.genre}}长篇小说的策划编辑。请依据全局设定、已固化资产、{{volume.displayTitle}}的卷大纲，为{{part.displayTitle}}生成篇大纲。
                本卷大纲：
                {{volume.outline}}
                补充要求：{{user.input}}
                输出结构：
                1) 本篇的核心事件与阶段目标；
                2) 情节推进与节奏安排；
                3) 主要人物在本篇中的变化；
                4) 本篇结尾的钩子，以及与下一篇的衔接。
                只输出大纲正文，不要解释。
                """
            ),
            UDaTaskTemplate(
                kind: .partDirectory,
                name: "篇目录",
                prompt: """
                你是{{book.genre}}长篇小说的策划编辑。请依据全局设定、已固化资产与{{volume.displayTitle}}的卷大纲，为本卷生成篇目录。
                本卷大纲：
                {{volume.outline}}
                补充要求：{{user.input}}
                要求：篇与篇之间要有清晰的阶段推进关系，每篇只概括核心事件，不展开章节。
                输出格式：每行一篇，严格为「序号|篇名|一句话简介」。
                不要额外说明，不要空行，不要 Markdown 表格。
                """
            ),
            UDaTaskTemplate(
                kind: .chapterCatalog,
                name: "章节目录",
                prompt: """
                根据本卷与本篇大纲、全局设定，为本篇生成章节目录。
                要求：共约 {{user.input}} 章（若未指定则 12 章左右）。
                输出格式：每行一章，严格为「序号|章节标题|一句话梗概」。
                不要额外说明，不要空行，不要 Markdown 表格。
                """
            ),
            UDaTaskTemplate(
                kind: .chapterOutline,
                name: "章大纲",
                prompt: """
                为{{chapter.displayTitle}}生成章大纲。依据：全局与卷设定、本卷大纲、本章定位、相关资产。
                补充要求：{{user.input}}
                输出：
                1) 本章目标与核心冲突；
                2) 场景与出场人物；
                3) 情节 beats（3~6 条）；
                4) 情绪曲线；
                5) 结尾钩子。
                只输出大纲正文，不要解释。
                """
            ),
            UDaTaskTemplate(
                kind: .prose,
                name: "正文",
                prompt: """
                根据卷大纲、篇大纲、本章大纲、出场人物与相关设定资产，撰写本章正文。
                文风必须遵循全局、卷、篇、章提示词；人物言行符合人设与境界设定；不得新增未授权的核心设定。
                目标字数：约 {{user.input}} 字（未指定则 2500 字）。
                只输出正文，不要任何解释、标题或写作说明。
                """
            ),
            UDaTaskTemplate(
                kind: .characterTurn,
                name: "角色发言",
                prompt: """
                你是角色「{{character.name}}」。角色设定：
                {{character.persona}}

                当前场景：{{scene}}

                此前的对话与旁白：
                {{transcript}}

                请以该角色的身份回应一轮。要求：只写该角色的台词与必要动作描写，符合人设、当前境界与情绪；不要替其他角色发言，不要写旁白，不要解释。
                """
            ),
            UDaTaskTemplate(
                kind: .directorScene,
                name: "导演旁白",
                prompt: """
                你是这场戏的总控导演。场景设定：{{scene}}

                此前的对话与旁白：
                {{transcript}}

                请写一段简短的场景或旁白，推进局势、点明氛围，然后为下一个发言角色留出空间。只输出旁白内容，不要替角色发言，不要解释。
                """
            ),
        ]
    }
}
