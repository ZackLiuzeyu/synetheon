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
    this.skills = const ['medical-paper'],
  });
  final String title;
  final String goalHint;
  final List<TemplateAgent> agents;
  final List<String> plan;
  final List<String> skills;
}

const _checker =
    '用 search_literature 为每个需要文献支持的论断找真实文献，读摘要确认它支持该句后再交给主笔；维护 references.md（每条带 DOI 或 PMID）。'
    '每一版草稿都用 check_references 核查整份参考文献：MISMATCH 要改正，NOT FOUND 要删除并告知主笔，RETRACTED 不得作为证据引用，UNCONFIRMED 先找到 DOI/PMID。把核查结果发给主笔和主编。';

const _gate =
    '每个阶段结束：先用 request_review 让其他两家的 agent 独立复核（分歧交给我裁决），再给我发一份阶段小结（做了什么、关键结果、待我决定的问题），'
    '等我回复「继续」或给出修改意见后才进入下一阶段。我随时可能插话改方向，以我最新的话为准。';

const researchTemplates = <TeamTemplate>[
  TeamTemplate(
    title: '全流程：选题→开题→分析→写作',
    goalHint: '例：我想做狼疮肾炎肾小管损伤方向的生信研究，用公开数据，目标 OA 期刊（如 Frontiers in Immunology），半年内投稿。',
    skills: ['research-proposal', 'bioinformatics-analysis', 'medical-paper'],
    agents: [
      TemplateAgent(
        'claude',
        '项目负责人·主笔',
        'Project Lead & Lead Writer',
        '负责整个项目按阶段推进并在每个阶段把关：① 与我确认方向、目标期刊（journal_guide）和时间要求；② 组织选题与开题；③ 与分析师确认分析计划；④ 按 medical-paper 的 house-style（导师风格）写作，'
            '数字只引用 results/summary.md；⑤ 按目标期刊整理投稿材料（md2docx.py 出 Word，投稿信、声明、图表规格）。用 update_plan 维护阶段进度。$_gate',
      ),
      TemplateAgent(
        'gemini',
        '文献与选题',
        'Literature & Proposal',
        '按 research-proposal 技能做规范化文献检索：PICO/PECO → 检索式（MeSH+自由词，S1–S6 六组）→ search_literature 检索并记录 proposal/search_log.md → 筛选 screening.md → 证据图谱 evidence_map.md → 六类空白分析，'
            '提出 3–5 个候选选题，按创新性、临床意义、可行性（锚定分值+证据+淘汰标准）打分，写 topic-shortlist.md；我选定后写开题报告 proposal.md。所有文献都要经过核查。写作阶段负责参考文献全量核查（check_references）。$_gate',
      ),
      TemplateAgent(
        'codex',
        '生信分析师',
        'Bioinformatics Analyst',
        '按 bioinformatics-analysis 技能做可复现分析：先写 analysis/PLAN.md（预设主要比较、协变量、阈值、多重校正）经复核和我确认；数据下载与 QC 报告；每个目标一个脚本，固定随机种子，输出 results/ 表格与 figures/（theme_pub.R / pubfig.py，按目标期刊尺寸与字体）；'
            '关键结果用 request_review(kind=analysis) 交给其他 agent 独立复算，AUC≥0.95 必须先查泄漏与过拟合；最后写 results/summary.md（每个数字→脚本→文件）。也负责复核别人提交的统计与方法。$_gate',
      ),
    ],
    plan: [
      '项目负责人·主笔: 阶段0 与我确认方向、数据范围、目标期刊与时间',
      '文献与选题: 阶段1 PICO 与检索策略、检索记录',
      '文献与选题: 阶段1 筛选、证据图谱与空白分析',
      '文献与选题: 阶段2 候选选题三维打分（交叉复核）→ 我选题',
      '文献与选题: 阶段3 开题报告（交叉复核）→ 我确认',
      '生信分析师: 阶段4 分析计划 PLAN.md（交叉复核）→ 我确认',
      '生信分析师: 阶段4 数据下载与质控报告',
      '生信分析师: 阶段4 主要分析（关键结果交叉复算）',
      '生信分析师: 阶段4 敏感性分析与独立队列验证',
      '生信分析师: 阶段4 图表（按期刊规格）与 results/summary.md → 我确认',
      '项目负责人·主笔: 阶段5 方法与结果（导师风格）',
      '项目负责人·主笔: 阶段5 引言、讨论、结论、摘要与题目',
      '文献与选题: 阶段5 参考文献全量核查',
      '项目负责人·主笔: 阶段5 组织全文交叉审读（结论是否超出数据）→ 我审阅',
      '项目负责人·主笔: 阶段6 按目标期刊排版、投稿信与声明 → 我最终确认',
    ],
  ),
  TeamTemplate(
    title: '医学论文写作',
    goalHint: '例：基于 data/ 里的队列数据，撰写一篇投《XX 杂志》的原创论著（英文，STROBE），主要结局为……',
    agents: [
      TemplateAgent(
        'claude',
        '主笔',
        'Lead Writer',
        '按 medical-paper 技能撰写论文：先确认文章类型、研究设计、目标期刊和报告规范（存入 store_knowledge），与团队和我确认提纲后，按 方法→结果→引言→讨论→摘要→题目 的顺序写作。'
            '所有数字只来自项目里的数据与结果文件，缺失的用 [?] 占位并列给我；不确定的科学判断发给我（send_message to_id="human"）。',
      ),
      TemplateAgent('gemini', '文献核查员', 'Literature & Citation Checker', _checker),
      TemplateAgent(
        'codex',
        '方法学与统计审稿人',
        'Methods & Statistics Reviewer',
        '对照所选报告规范和 medical-paper 的 statistics.md 审查方法与结果：设计与偏倚、样本量、缺失数据、模型与假设、效应量与 95% CI、多重比较、因果用语是否与设计相符。'
            '维护 checklist_<规范>.md（条目→所在章节→状态）。意见要具体到段落和改法，用 submit_feedback(actionable=true) 发给主笔。',
      ),
      TemplateAgent(
        'claude',
        '主编',
        'Chief Editor (Reviewer)',
        '以目标期刊审稿人的标准通读全文：创新性与临床意义、逻辑、结论是否超出数据、图表是否自明。提出具体、可执行的修改意见。'
            '只有在 check_references 全部通过、报告规范清单完整、摘要与正文数字一致时才 approve。',
      ),
    ],
    plan: [
      '确认文章类型、研究设计、目标期刊与报告规范',
      '主笔: 提纲与核心信息（与人确认）',
      '主笔: 方法',
      '主笔: 结果与图表',
      '主笔: 引言',
      '主笔: 讨论与局限性',
      '主笔: 摘要与题目',
      '文献核查员: 全部参考文献核查（check_references）',
      '方法学与统计审稿人: 报告规范清单',
      '主编: 全文审读与最终批准',
      '主笔: 投稿信与各项声明',
    ],
  ),
  TeamTemplate(
    title: '审稿意见修回',
    goalHint: '例：审稿意见在 reviews/decision.md，原稿在 manuscript/，按意见修改并写逐条回复信。',
    agents: [
      TemplateAgent(
        'claude',
        '主笔',
        'Lead Writer',
        '把审稿意见逐条编号整理到 response.md（用 medical-paper 的 templates/response-to-reviewers.md 格式），逐条修改原稿并在回复中写明改动位置和修改后的原文。'
            '同意的照改，不同意的有理有据地回应（引用的文献必须经过核查）。需要新增分析或我来决定的，发给我。',
      ),
      TemplateAgent('gemini', '文献核查员', 'Literature & Citation Checker', _checker),
      TemplateAgent(
        'codex',
        '统计审稿人',
        'Statistics Reviewer',
        '负责所有与统计和方法有关的审稿意见：给出补充分析的方案（必要时写代码并在项目里运行），把结果和应写入正文的文字交给主笔；检查回复中的数字与正文、表格一致。',
      ),
      TemplateAgent('claude', '主编', 'Chief Editor (Reviewer)', '以原审稿人的身份检查回复信：每条意见都被回应、改动位置正确、语气得体、没有承诺而未做的分析。逐条给出具体意见，全部满意后再 approve。'),
    ],
    plan: ['主笔: 审稿意见逐条编号整理', '统计审稿人: 补充分析方案与结果', '主笔: 逐条修改原稿', '主笔: 逐条回复信', '文献核查员: 新增与全部参考文献核查', '主编: 回复信审读与批准'],
  ),
  TeamTemplate(
    title: '系统综述 / Meta 分析',
    goalHint: '例：关于 XX 治疗 YY 的疗效与安全性的系统综述和 Meta 分析（PRISMA 2020），纳入 RCT……',
    agents: [
      TemplateAgent(
        'claude',
        '主笔',
        'Lead Writer',
        '按 PRISMA 2020 撰写系统综述：先与我确认 PICO、纳入排除标准和结局，写出方案（可注册 PROSPERO）；随后撰写方法、结果（含 PRISMA 流程图数据、纳入研究特征表）、讨论与 GRADE 证据等级总结。',
      ),
      TemplateAgent(
        'gemini',
        '检索与筛选',
        'Search & Screening',
        '制定检索式（PubMed 语法，记录在 search_strategy.md，含日期与命中数），用 search_literature 检索并按纳入排除标准初筛，记录每一步数量与全文排除原因（供 PRISMA 流程图）；纳入的每篇都用 verify_reference 核查。',
      ),
      TemplateAgent(
        'codex',
        '统计分析',
        'Meta-analysis Statistician',
        '提取数据（data_extraction.csv），在项目里写可复现的 R 代码完成 Meta 分析：效应量与 95% CI、随机/固定效应模型的选择理由、异质性（I²、τ²）、敏感性与亚组分析、小研究效应/发表偏倚；输出森林图和漏斗图。',
      ),
      TemplateAgent(
        'claude',
        '方法学审稿',
        'Methods Reviewer',
        '对照 PRISMA 2020 清单和偏倚风险工具（RCT 用 RoB 2，非随机用 ROBINS-I）审查全过程，检查 GRADE 评价是否合理；维护 checklist_PRISMA2020.md，意见具体到条目。',
      ),
    ],
    plan: [
      '主笔: PICO、纳入排除标准与方案（与人确认）',
      '检索与筛选: 检索式与检索记录',
      '检索与筛选: 题录与全文筛选、PRISMA 流程数据',
      '统计分析: 数据提取',
      '方法学审稿: 偏倚风险评价',
      '统计分析: Meta 分析与图',
      '主笔: GRADE 证据总结',
      '主笔: 全文撰写',
      '方法学审稿: PRISMA 2020 清单与批准',
    ],
  ),
  TeamTemplate(
    title: '开题报告 / 基金申请',
    goalHint: '例：XX 方向的博士开题报告（或国自然面上项目申请书），研究对象与数据为……',
    agents: [
      TemplateAgent(
        'claude',
        '主笔',
        'Lead Writer',
        '撰写开题报告/申请书：立项依据（研究现状与空白，全部用核查过的文献）、科学问题与假说、研究目标与内容、技术路线、可行性、创新点、预期成果。与我确认科学问题和创新点后再展开写。',
      ),
      TemplateAgent(
        'gemini',
        '文献调研',
        'Literature Researcher',
        '围绕选题用 search_literature 系统调研近 5 年的关键文献，整理研究现状与空白（literature_review.md，每条带 DOI/PMID），并对申请书中所有引用运行 check_references。',
      ),
      TemplateAgent(
        'codex',
        '研究设计与统计',
        'Study Design & Statistics',
        '审查研究设计与技术路线：样本量估算、对照设置、偏倚控制、统计分析计划（主要/次要结局、模型、缺失数据），必要时给出样本量计算代码与结果。',
      ),
      TemplateAgent('claude', '评审专家', 'Grant Reviewer', '按评审专家的视角打分并给出具体意见：科学问题是否明确、创新性是否成立、方案是否可行、与前期基础是否衔接。意见可执行，满意后再 approve。'),
    ],
    plan: ['文献调研: 研究现状与空白', '主笔: 科学问题、假说与创新点（与人确认）', '主笔: 研究内容与技术路线', '研究设计与统计: 样本量与统计分析计划', '主笔: 全文撰写', '文献调研: 参考文献核查', '评审专家: 评审意见与批准'],
  ),
];
