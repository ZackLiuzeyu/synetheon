# Citations

## Integrity (the part that gets papers rejected or retracted)
- Language models produce **plausible but non-existent references**: right-looking authors,
  journals and years for papers that were never published. Treat every reference you recall
  as unverified until a tool confirms it.
- Tools available to every agent on the team:
  - `search_literature(query)` — PubMed, most relevant first, with DOI/PMID; flags retractions.
  - `verify_reference(...)` — one reference: VERIFIED / MISMATCH / UNCONFIRMED / NOT FOUND / RETRACTED.
  - `check_references([...])` — a whole list at once, with a summary.
- A VERIFIED reference exists and matches its citation; it does **not** prove the paper
  supports your sentence. Check the abstract (or full text) for the specific claim.
- Cite **primary sources** for findings (the trial, not a review quoting it), current
  guidelines for recommendations, and systematic reviews for summaries of evidence.
- Do not cite retracted work as evidence. Check reference lists of old drafts again before
  submission: retractions happen after you cite.
- Do not pad references; do not cite your own work without reason; cite contradicting evidence.
- Preprints are labelled as such ("[preprint]") and replaced by the published version when available.

## Keeping references
- One file (`references.md` or `references.bib`) with DOI and/or PMID for every entry.
- In the draft, cite by key or number consistently; the reference manager's numbering is final.

## Formats

### Vancouver / ICMJE (most medical journals; NLM abbreviations)
List up to 6 authors, then "et al." (journal rules vary: some list 3, some all).
```
Polack FP, Thomas SJ, Kitchin N, Absalon J, Gurtman A, Lockhart S, et al. Safety and efficacy of the BNT162b2 mRNA Covid-19 vaccine. N Engl J Med. 2020;383(27):2603-15. doi:10.1056/NEJMoa2034577
```

### AMA (JAMA network): up to 6 authors, then et al.; italic journal; doi at end
```
Polack FP, Thomas SJ, Kitchin N, et al. Safety and efficacy of the BNT162b2 mRNA Covid-19 vaccine. N Engl J Med. 2020;383(27):2603-2615. doi:10.1056/NEJMoa2034577
```

### GB/T 7714-2015（中文期刊、学位论文）
文献类型标识：[J] 期刊，[M] 专著，[D] 学位论文，[C] 会议，[R] 报告，[EB/OL] 网络文献。
前 3 位作者后加"等"或"et al"。
```
[1] POLACK F P, THOMAS S J, KITCHIN N, et al. Safety and efficacy of the BNT162b2 mRNA Covid-19 vaccine[J]. N Engl J Med, 2020, 383(27): 2603-2615.
[2] 张三, 李四, 王五, 等. 题名[J]. 中华医学杂志, 2021, 101(3): 123-128.
```

In-text: numbered in order of first citation (Vancouver/AMA/GB/T 7714 顺序编码制), superscript
or square brackets per the journal; author–year only if the journal uses it.
