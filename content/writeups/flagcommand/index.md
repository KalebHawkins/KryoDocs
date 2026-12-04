---
title: Flag Command
date: 2026-11-30
description: A browser text-adventure that ships its own secret commands to the client.
kind: challenge
category: web
difficulty: very easy
draft: false
retired: true
tags: [web, ctf, cyber-apocalypse-2024, client-side]
---

Flag Command is a web challenge from Cyber Apocalypse 2024. It's a terminal-style
text adventure in the browser: you type commands and the game responds. The flag
sits behind a sequence of commands the interface never offers you.

Flag is redacted.

## Recon

The whole game runs client-side. The front-end JavaScript defines the commands it
accepts in an `availableOptions` object, grouped by category (movement, combat, and
so on). Reading that bundle in DevTools shows one category the UI never renders: a
`secret` list of extra commands. The same data is served straight from the
`/api/options` endpoint, so you don't even need to dig through the script.

## Solve

The secret category spells out the exact command sequence the game is waiting for.
Entering those commands in order — or POSTing the sequence to `/api/monitor`, the
endpoint the game calls on each submission — makes the server return the flag.

## Notes

- Nothing here was ever secret. The "hidden" commands are shipped to the browser in
  plain JavaScript and handed out again by the API. Anything the client can see, the
  user can see.
- The intended lesson is client-side trust: the server validated a sequence that it
  had already told the client about. Hiding data in the front end is not a control.
