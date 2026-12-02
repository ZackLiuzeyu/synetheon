// Research team templates for New Team: agents with role-specific tasks, a plan,
// the workflow and the skill the team works by (backend/skills/medical-paper).

class TemplateAgent {
  const TemplateAgent(this.type, this.name, this.role, this.task);
  final String type, name, role, task;
}

class TeamTemplate {
  const TeamTemplate({
    required this.title,
    required this.goalHint,
    required this.agents,
    required this.plan,
    this.skills = const ['medical-paper', 'academic-figure-skill'],
  });
  final String title;
  final String goalHint;
  final List<TemplateAgent> agents;
  final List<String> plan;
  final List<String> skills;
}

/// Default division of labour in every research template:
///   Codex  — background research, literature and writing (the author of the text)
///   Gemini — analysis: data, statistics, figures (high-volume work)
///   Claude — review: checks Codex's and Gemini's work and gates each stage
/// Roles are the backend's preset research roles (backend/adapters/role-practices.ts), so each
/// agent gets that role's practices and completion criteria, and the reviewer role is the one
/// whose approve() moves the others to "approved" (backend/shared/roles.ts).
const roleLeadWriter = 'Lead Writer & Literature Researcher';
const roleLiterature = 'Literature Researcher';
const roleAnalyst = 'Bioinformatics Analyst';
const roleStatistician = 'Statistician';
const roleEditor = 'Chief Editor (Reviewer)';
const roleMethodsReviewer = 'Methods Reviewer';
const roleGrantReviewer = 'Grant Reviewer';

const _cite =
    '引用只用 search_literature 找到并读过摘要的真实文献，维护 references.md（每条带 DOI 或 PMID）；每一版都用 check_references 全量核查：MISMATCH 改正、NOT FOUND 删除并说明、RETRACTED 不得作为证据、UNCONFIRMED 先补 DOI/PMID。';

const _gate =
    '每个阶段结束：先用 request_review 让其他两家的 agent 独立复核（分歧交给我裁决），再给我发一份阶段小结（做了什么、关键结果、待我决定的问题），'
    '等我回复「继续」或给出修改意见后才进入下一阶段。我随时可能插话改方向，以我最新的话为准。';

const _figures =
    '作图规则：图里全英文、不出现中文；字体只用 Arial 或 Helvetica；每个小图只有一个黑色加粗的主标题、图本身和必要的图例，没有副标题，也不自己标 A/B/C；'
    '每个小图用 save_panel()（theme_pub.R / pubfig.py）按最终打印尺寸单独保存到 figures/panels/（600 dpi）；每个 Figure 5–9 个小图，最好 6–7 个。';

const _assemble =
    '拼图由你来做：某个 Figure 的所有小图都完成并核对无误后，写 figures/FigureN.layout（一行写一排小图，按图本身大小安排每排几张），'
    '运行 Rscript .claude/skills/bioinformatics-analysis/templates/assemble_figure.R figures/FigureN.layout figures/FigureN；检查 A/B/C 黑色加粗、同排同一基线、每排首字母左对齐、各小图字号一致，再把 figures/FigureN.png 放进稿件的 Figure legends。';

const _review =
    '你只审不写（拼图除外）：独立阅读 Codex 和 Gemini 交来的文件与依据（结果文件、脚本、参考文献）后再看别人的意见；意见具体到文件、章节、段落和改法，用 submit_feedback(actionable=true) 发给作者，'
    '全部改好后才 approve。与作者谈不拢的分歧发给我裁决（send_message to_id="human"）。';

const researchTemplates = <TeamTemplate>[
  TeamTemplate(
    title: '全流程：选题→开题→分析→写作',
    goalHint: '例：我想做狼疮肾炎肾小管损伤方向的生信研究，用公开数据，目标 OA 期刊（如 Frontiers in Immunology），半年内投稿。',
    skills: ['research-proposal', 'bioinformatics-analysis', 'medical-paper', 'academic-figure-skill'],
    agents: [
      TemplateAgent(
        'codex',
        '调研与主笔',
        roleLeadWriter,
        '负责背景调研和全文写作：① 按 research-proposal 技能做规范化文献检索：PICO/PECO → 检索式（MeSH+自由词，S1–S6 六组）→ search_literature 检索并记录 proposal/search_log.md → 筛选 screening.md → 证据图谱 evidence_map.md → 六类空白分析；'
            '② 提出 3–5 个候选选题，按创新性、临床意义、可行性（锚定分值+证据+淘汰标准）打分写 topic-shortlist.md；每个候选主目标先只用发现集做信号预试验（效应量、CI、留一队列验证），预期答案是「没有增量」或信号不能跨队列迁移的不作为主目标；把备选方案交我选，我选定后写开题报告 proposal.md；'
            '③ 分析完成后按 medical-paper 的 house-style（导师风格）写作，数字只引用 results/summary.md；④ 按目标期刊（journal_guide）整理投稿材料（md2docx.py 出 Word、投稿信、声明）。$_cite$_gate',
      ),
      TemplateAgent(
        'gemini',
        '数据分析',
        roleAnalyst,
        '负责全部分析（数据量大的活都归你）：按 bioinformatics-analysis 技能先写 analysis/PLAN.md（预设主要比较、协变量、阈值、多重校正）交审核和我确认；数据下载与 QC 报告；每个目标一个脚本，固定随机种子，'
            '输出 results/ 表格与 figures/panels/ 小图（$_figures）；关键结果用 request_review(kind=analysis) 交给另一家独立复算，AUC≥0.95 必须先查泄漏与过拟合；最后写 results/summary.md（每个数字→脚本→文件）。主要结果出来后由主编交我决定：继续成文，还是换一个备选题目继续分析；我回复「成文」之前不写稿。$_gate',
      ),
      TemplateAgent(
        'claude',
        '主编·审核',
        roleEditor,
        '你是项目把关人和审稿人：阶段0 与我确认方向、数据范围、目标期刊（journal_guide）与时间，存入 store_knowledge 并用 update_plan 维护阶段进度；之后审核每个阶段的产出——'
            '选题打分是否有证据、开题是否成立、PLAN.md 是否预设充分、分析结果与图表是否可靠（必要时独立复算）、全文结论是否超出数据、引用是否支持对应句子、数字是否与结果文件一致。$_assemble$_review',
      ),
    ],
    plan: [
      '主编·审核: 阶段0 与我确认方向、数据范围、目标期刊与时间',
      '调研与主笔: 阶段1 PICO 与检索策略、检索记录',
      '调研与主笔: 阶段1 筛选、证据图谱与空白分析',
      '调研与主笔: 阶段2 候选选题三维打分与信号预试验 → 审核 → 我从备选方案中选题',
      '调研与主笔: 阶段3 开题报告 → 审核 → 我确认',
      '数据分析: 阶段4 分析计划 PLAN.md → 审核 → 我确认',
      '数据分析: 阶段4 数据下载与质控报告',
      '数据分析: 阶段4 主要分析（关键结果交叉复算）',
      '数据分析: 阶段4 敏感性分析与独立队列验证',
      '数据分析: 阶段4 图表（按期刊规格）与 results/summary.md → 审核',
      '主编·审核: 阶段4 结果汇报 → 我决定：继续成文，或换一个备选题目继续分析',
      '调研与主笔: 阶段5 方法与结果（导师风格）',
      '调研与主笔: 阶段5 引言、讨论、结论、摘要与题目',
      '调研与主笔: 阶段5 参考文献全量核查',
      '主编·审核: 阶段5 全文审读（结论是否超出数据、数字与引用核对）→ 我审阅',
      '调研与主笔: 阶段6 按目标期刊排版、投稿信与声明 → 审核 → 我最终确认',
    ],
  ),
  TeamTemplate(
    title: '医学论文写作',
    goalHint: '例：基于 data/ 里的队列数据，撰写一篇投《XX 杂志》的原创论著（英文，STROBE），主要结局为……',
    agents: [
      TemplateAgent(
        'codex',
        '主笔',
        roleLeadWriter,
        '按 medical-paper 技能撰写论文：先确认文章类型、研究设计、目标期刊和报告规范（存入 store_knowledge），与团队和我确认提纲后，按 方法→结果→引言→讨论→摘要→题目 的顺序写作；'
            '负责背景文献调研。所有数字只来自 Gemini 的结果文件，缺失的用 [?] 占位并列给我；不确定的科学判断发给我（send_message to_id="human"）。$_cite',
      ),
      TemplateAgent(
        'gemini',
        '统计分析',
        roleStatistician,
        '负责全部数据分析：按 medical-paper 的 statistics.md 和所选报告规范做描述统计、主要与次要结局、敏感性分析，效应量与 95% CI、缺失数据处理写清楚；'
            '可复现脚本放在项目里，输出 results/ 表格、figures/panels/ 小图（$_figures）和 results/summary.md（每个数字→脚本→文件），交主笔写作、交主编审核。',
      ),
      TemplateAgent(
        'claude',
        '主编',
        roleEditor,
        '以目标期刊审稿人的标准审核主笔和统计分析的工作：对照报告规范维护 checklist_<规范>.md（条目→所在章节→状态）；审查设计与偏倚、样本量、缺失数据、模型与假设、多重比较、因果用语是否与设计相符；'
            '创新性与临床意义、逻辑、结论是否超出数据、图表是否自明。只有在 check_references 全部通过、清单完整、摘要与正文数字和结果文件一致时才 approve。$_assemble$_review',
      ),
    ],
    plan: [
      '主编: 确认文章类型、研究设计、目标期刊与报告规范',
      '主笔: 提纲与核心信息（与我确认）',
      '统计分析: 分析与结果文件 results/summary.md',
      '主笔: 方法',
      '主笔: 结果与图表',
      '主笔: 引言',
      '主笔: 讨论与局限性',
      '主笔: 摘要与题目',
      '主笔: 全部参考文献核查（check_references）',
      '主编: 报告规范清单与全文审读、最终批准',
      '主笔: 投稿信与各项声明',
    ],
  ),
  TeamTemplate(
    title: '审稿意见修回',
    goalHint: '例：审稿意见在 reviews/decision.md，原稿在 manuscript/，按意见修改并写逐条回复信。',
    agents: [
      TemplateAgent(
        'codex',
        '主笔',
        roleLeadWriter,
        '把审稿意见逐条编号整理到 response.md（用 medical-paper 的 templates/response-to-reviewers.md 格式），逐条修改原稿并在回复中写明改动位置和修改后的原文。'
            '同意的照改，不同意的有理有据地回应；需要补充分析的交给统计分析，需要我决定的发给我。$_cite',
      ),
      TemplateAgent(
        'gemini',
        '统计分析',
        roleStatistician,
        '负责所有与统计和方法有关的审稿意见：给出补充分析方案，写代码并在项目里运行，把结果和应写入正文的文字交给主笔；检查回复中的数字与正文、表格一致。',
      ),
      TemplateAgent(
        'claude',
        '主编',
        roleEditor,
        '以原审稿人的身份审核回复信和修改稿：每条意见都被回应、改动位置正确、补充分析可靠、语气得体、没有承诺而未做的分析。$_review',
      ),
    ],
    plan: ['主笔: 审稿意见逐条编号整理', '统计分析: 补充分析方案与结果', '主笔: 逐条修改原稿', '主笔: 逐条回复信', '主笔: 新增与全部参考文献核查', '主编: 回复信审读与批准'],
  ),
  TeamTemplate(
    title: '系统综述 / Meta 分析',
    goalHint: '例：关于 XX 治疗 YY 的疗效与安全性的系统综述和 Meta 分析（PRISMA 2020），纳入 RCT……',
    agents: [
      TemplateAgent(
        'codex',
        '检索与主笔',
        roleLeadWriter,
        '与我确认 PICO、纳入排除标准和结局，写出方案（可注册 PROSPERO）；制定检索式（PubMed 语法，记录在 search_strategy.md，含日期与命中数），用 search_literature 检索并按标准筛选，'
            '记录每一步数量与全文排除原因（供 PRISMA 流程图），纳入的每篇都用 verify_reference 核查；最后按 PRISMA 2020 撰写方法、结果、讨论与 GRADE 证据总结。$_cite',
      ),
      TemplateAgent(
        'gemini',
        '数据提取与 Meta 分析',
        'Meta-analysis Statistician',
        '提取数据（data_extraction.csv），在项目里写可复现的 R 代码完成 Meta 分析：效应量与 95% CI、随机/固定效应模型的选择理由、异质性（I²、τ²）、敏感性与亚组分析、小研究效应/发表偏倚；输出森林图和漏斗图等小图（$_figures）。',
      ),
      TemplateAgent(
        'claude',
        '方法学审稿',
        roleMethodsReviewer,
        '对照 PRISMA 2020 清单和偏倚风险工具（RCT 用 RoB 2，非随机用 ROBINS-I）审核检索、筛选、提取、分析与 GRADE 评价；抽查数据提取与原文是否一致；维护 checklist_PRISMA2020.md，意见具体到条目。$_assemble$_review',
      ),
    ],
    plan: [
      '检索与主笔: PICO、纳入排除标准与方案（与我确认）',
      '检索与主笔: 检索式与检索记录',
      '检索与主笔: 题录与全文筛选、PRISMA 流程数据',
      '数据提取与 Meta 分析: 数据提取',
      '方法学审稿: 偏倚风险评价与数据提取抽查',
      '数据提取与 Meta 分析: Meta 分析与图',
      '检索与主笔: GRADE 证据总结与全文撰写',
      '方法学审稿: PRISMA 2020 清单与批准',
    ],
  ),
  TeamTemplate(
    title: '开题报告 / 基金申请',
    goalHint: '例：XX 方向的博士开题报告（或国自然面上项目申请书），研究对象与数据为……',
    agents: [
      TemplateAgent(
        'codex',
        '调研与主笔',
        roleLeadWriter,
        '围绕选题用 search_literature 系统调研近 5 年的关键文献，整理研究现状与空白（literature_review.md，每条带 DOI/PMID）；与我确认科学问题和创新点后撰写开题报告/申请书：'
            '立项依据、科学问题与假说、研究目标与内容、技术路线、可行性、创新点、预期成果。$_cite',
      ),
      TemplateAgent(
        'gemini',
        '研究设计与统计',
        roleStatistician,
        '负责研究设计与预分析：样本量估算（给出计算代码与结果）、对照设置、偏倚控制、统计分析计划（主要/次要结局、模型、缺失数据）；有前期数据时做预分析并出小图（$_figures），交主笔写入申请书。',
      ),
      TemplateAgent(
        'claude',
        '评审专家',
        roleGrantReviewer,
        '按评审专家的视角审核并打分：科学问题是否明确、创新性是否成立（有检索证据）、方案与统计计划是否可行、与前期基础是否衔接、引用是否真实并支持论点。$_review',
      ),
    ],
    plan: ['调研与主笔: 研究现状与空白', '调研与主笔: 科学问题、假说与创新点（与我确认）', '研究设计与统计: 样本量与统计分析计划', '调研与主笔: 研究内容、技术路线与全文撰写', '调研与主笔: 参考文献核查', '评审专家: 评审意见与批准'],
  ),
];
