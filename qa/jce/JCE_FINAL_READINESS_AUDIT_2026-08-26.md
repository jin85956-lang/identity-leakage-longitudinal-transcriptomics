# JCE final readiness audit

Date: 2026-08-26

## Status

**Scientific and manuscript-format status: PASS.** Authorship, affiliation, corresponding-author contact details, competing interests, ethics, CRediT, acknowledgments, originality, preprint status, concurrent-submission status, and the public GitHub repository are complete. The manuscript is not yet upload-ready because the permanent archive DOI, the Elsevier declarations-tool output, and the editable DOCX remain outstanding.

## Scientific lock

The final pass preserved all populations, task definitions, validation arms, models, repetitions, feature caps, outcomes, estimates, confidence intervals, heterogeneity measures, permutation counts, citations, limitations, and post-primary labels. No task or unattractive result was removed. No causal, novelty, or clinical-action claim was strengthened.

## High-risk claim inventory

- `SHARED`: “found no study” in the Introduction. The sentence supplies the prespecified cutoff (2026-08-22), screened denominator (2137 DOI/title-deduplicated records), and predefined direct-collision criterion. The next sentence explicitly limits the statement to a bounded empirical gap. Disposition: PASS AS BOUNDED CLAIM.
- `SEMANTIC_ONLY`: none.
- Supplementary uses of “first” and “unique” refer to task chronology, seed subsets, repository ordering, or within-participant consistency; none asserts literature-wide novelty.

## Corrected defects

1. `INT-2`: Supplementary Methods described the pre-JCE organization as six main and eight supplementary figures although the submission contains five main and nine supplementary figures. The text now reports 14 analytic figures and explains the JCE organization.
2. `SEC-2`: The JCE guide requests a separate glossary. `GLOSSARY_JCE_2026-08-26.md` was added without changing scientific definitions.
3. `SEC-2`: Elsevier's updated generative-AI policy requires research-process use to be described in Methods. A bounded disclosure was added; the existing declaration remains before the references.
4. `INT-2`: Nature Communications article numbers were missing from references 6 and 7. Article numbers 1829 and 3337 were added after verification against the publisher records.
5. `INT-2`: The title-page and submission-package word count was updated from 1,980 to 2,045 after the Methods disclosure was added.

## Changed-span record

| File/location | Issue | Source span | Replacement/action |
|---|---|---|---|
| Supplementary Methods, Quality assurance | INT-2 | “all six main and eight supplementary figures” | “all 14 analytic figures”; added the verified five-main/nine-supplementary submission organization |
| References 6 and 7 | INT-2 | `2024;15.` and `2025;16.` | `2024;15:1829.` and `2025;16:3337.` |
| Methods 2.5 | SEC-2 | no research-process AI disclosure in Methods | added a specific disclosure bounded to code, orchestration, documentation, and language editing, plus author oversight |
| JCE submission set | SEC-2 | no separate glossary | added a standalone glossary of validation terms |
| Title page and package instructions | INT-2 | 1,980 words | 2,045 words |

## Mechanical checks

- JCE format QA: 18/18 PASS.
- Underlying manuscript/data consistency QA: 15/15 PASS.
- Main text: 2,045 words; abstract: 250 words.
- Main figures/tables: 5/2; supplementary figures/tables: 9/10.
- References: 12/12 cited and resolved.
- Guarded figure pairs: all present as nonempty SVG and 320-dpi PNG.
- Deterministic high-risk scanner: one bounded “no study” flag; no supplementary-method flag.

## Author-owned blockers before upload

1. Competing-interest DOCX generated through the Elsevier declarations tool; the manuscript statement already records no competing interests.
2. Permanent archive DOI for the versioned public code/results release; the GitHub repository URL is complete.
3. Confirmation that the AI-use statements accurately describe the author's review and oversight.
4. Single-column editable DOCX production after the fields above are supplied.

## Public archive preparation

A sanitized public-release candidate has been assembled at `release/IDENTITY_LEAKAGE_BENCHMARK_PUBLIC_RELEASE_2026-08-26.zip`. It contains 198 manifested files; all 198 SHA-256 hashes and byte sizes passed verification. The package excludes the manuscript, title page, cover letter, downloaded expression matrices, serialized task objects, compiled Python caches, private contacts, local usernames, machine names, and private filesystem paths. Executable code is licensed under MIT; author-generated documentation and result materials are licensed under CC BY 4.0. Public upload now depends only on establishing the remote repository and permanent archive metadata.

These are genuine submission requirements, not reasons to rerun or redesign the analysis.
