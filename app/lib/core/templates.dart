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

const researchTemplates = <TeamTemplate>[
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
