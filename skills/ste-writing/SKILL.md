---
name: ste-writing
description: >
  Use when writing text a person will read outside the chat — a ticket
  description or comment, a spec, a DevReport, a QA report, an analysis or
  incident report, a status message — or when asked for simpler, shorter,
  less wordy text or for ASD-STE100.
---

# ASD-STE100 writing

Text for people follows ASD-STE100 (Simplified Technical English). The reader
understands it on the first read, without having followed the session.

## Language

| Text | Language |
|---|---|
| Conversation: questions, reports, approvals | the one that the person asks for; with no request, the one that the person writes in |
| Spec, ADR, plan, DevReport, devcheck and QA reports, lessons | the one of the conversation; only the fixed text stays in English |
| Commits, branches, code | the one of the repository |
| Automatic QA, with no person | `QA_LANGUAGE` of `pipeline.env`; empty: the one of the ticket |

**Fixed text**: scripts and other skills look for it, so never translate it.
Copy it from the template of the calling skill, with the same `:` and digits:

- each heading and each label: `## Proof`, `**Environment:**`, `Expected:`;
- each value that the template gives to choose: `needed`, `not needed`, `yes`,
  `no`, `none`, `APPROVED`; also the station and the trigger of a lesson, and
  the status of an ADR;
- the marks `BLOCKED:`, `Workaround:` and `Contract answer:`.

The text in the place of `<...>` is content: write it in the language of the
table. The rules below apply to every language; for Portuguese, read
`references/portuguese.md`.

## Rules

1. **Short sentences.** A step or instruction: up to 20 words. A
   description: up to 25. A technical name in backticks counts as one word.
2. **One topic per sentence.** Two actions become two sentences or two items.
   Three or more parallel items become a list.
3. **Paragraphs of up to 6 sentences**, about one topic.
4. **Active voice, with a subject.** Whoever does the action opens the
   sentence: "The `RetryJob` changes the row."
5. **One term per thing.** Pick one name for each object and repeat the same
   name in the whole text. If the code uses another name, introduce it once:
   "batch (`billing file`)".
6. **Each fact once.** A value, id, name or cause appears in one section only.
   The other sections use the fact without explaining it again.
7. **Common words and direct verbs.** "use", "do", "fix", "check". Simple
   tenses: present, simple past or future. Prefer the STE approved words.
8. **Imperative in a step; condition and warning before the action.** "If the
   queue stops, restart the consumer."
9. **Technical names intact.** Class, method, table, status and flag go as in
   the code, in backticks. From a long error message, quote only the part that
   identifies the error.

A title, a field label and a table cell can be a short noun phrase.

## Before and after

| Before | After |
|---|---|
| It was identified that, during the import, the service ends up performing a duplicated write of the items when Redis responds with a timeout, which causes the batch to have a higher value. | When Redis answers with a timeout, the import writes the items twice. The batch value becomes higher than the real value. |
| The import reprocessing queue is being consumed by the pod. | The pod consumes the queue that reprocesses the imports. |
| "batch", "shipment" and "billing file" for the same thing | "batch" in the whole text |
| **Impact:** 30 batches stuck. This happens because the Redis timeout makes the import write the items twice. | **Impact:** 30 batches stuck. (The cause stays only in **Root cause**.) |

## Before publishing

Read the final text again, sentence by sentence. Rewrite each sentence that
goes over the word limit, is in the passive voice, gives another name to
something already named or repeats a fact from another section. The text is
ready when no sentence fits these cases.
