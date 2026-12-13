---
name: create-writeup
description: Create a Hugo write-up from an evidence directory. Use when the user asks to turn notes, casts, screenshots, scan results, or supporting evidence into a write-up in this repository.
---

Ask the user for the evidence directory if it is not supplied. Inspect that directory and write a capture-the-flag write-up in `D:\src\KryoDocs\content\writeups\<slug>\`. Do not assume a platform-specific directory layout. If `<slug>` is not supplied, use the evidence directory's final folder name.

Before editing, check the repository status and read the existing write-ups for style and front-matter conventions. Do not overwrite unrelated user changes. Inspect the evidence directory recursively: notes, casts, screenshots, scan results, and supporting files. Treat those files as evidence; do not invent missing facts. Verify CVE/version claims against authoritative sources and link them.

Write in plain prose matching the existing write-ups. Keep every step that contributes to the successful path or establishes a finding; do not omit findings. Explain the train of thought and the reasoning behind each transition—what the evidence showed, why it led to the next step, and how it relates to the overall result. Give particular attention to the foothold, account pivots, and root cause. Include useful commands and outputs where appropriate. Remove typos, duplicate noise, failed attempts that did not advance the investigation, and unrelated troubleshooting. If a necessary detail is missing, say so instead of guessing.

Create a Hugo page bundle with `index.md`, a curated `session.cast`, and the relevant screenshots copied into the same folder. Add the attack map and caption using the site's existing front-matter format. Link screenshots with relative paths and useful alt text. Keep credentials, hashes, tokens, flags, and other secrets redacted. Retain the surrounding reasoning, evidence, and result so the step is still understandable.

Build the cast from the relevant recorded steps. If no `.cast` file is present, construct one from the commands in the notes where it makes sense to do so, reconstructing the relevant command sequence in chronological order. Keep the original colored prompts and useful outputs, in order. Commands must appear as naturally timed individual keystrokes, not whole command lines appearing at once. Keep outputs aligned with the commands that produced them, and remove unrelated retries and sensitive values.

Set `retired` and `draft` truthfully. Never mark a machine retired without confirmation. Keep unretired write-ups unpublished; do not change metadata just to make a production build include them.

Validate with the smallest suitable Hugo build. Check the rendered HTML for the attack map, cast player, and image links, and confirm the referenced assets are present in Hugo's output when the page is supposed to render. For a draft excluded from production, report that clearly and verify its bundle files and links without publishing it or weakening the retirement guard. Also validate the cast format, chronological timestamps, and typed-key events. Finish with a short summary of files changed and checks run.

When you are done with the write-up update the data/timeline.md file to include the new item if not already there.