---
title: kryostats
date: 2026-11-29
description: Pulls my HackTheBox and GitHub stats into this site, nightly.
repo: https://github.com/KalebHawkins/kryostats
lastmod: 2026-11-29T16:56:54Z
tags: [go, tools]
---

[kryostats](https://github.com/KalebHawkins/kryostats) refreshes the numbers on this site's home page. It reads my GitHub and HackTheBox stats from their APIs and writes them into the site's data file, leaving the fields it cannot fetch alone. A GitHub Action runs it every night and rebuilds the site when the numbers change.

## Usage

```
go run github.com/KalebHawkins/kryostats@latest --out data/stats.yaml
```

| Flag | Default | Meaning |
|------|---------|---------|
| `--out` | the site's stats.yaml | File to read and write |
| `--dry-run` | false | Print the result instead of writing |

It reads `HTB_TOKEN` and `HTB_USERID` from the environment.
