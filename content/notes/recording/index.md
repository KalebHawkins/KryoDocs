---
title: Recording Terminal Sessions
date: 2026-12-04
description: Recording, naming, replaying, and cleaning up terminal sessions with asciinema.
lastmod: 2026-12-04T15:44:44Z
draft: false
tags: [asciinema, terminal, cli]
---

## Getting Started

I use `asciinema` to record terminal sessions for the video casts in my write-ups.

## Installing

```sh
sudo apt install asciinema -y
```

## Usage

I keep cast filenames consistent so recordings are easy to find later:

```sh
asciinema rec -i 1 -t 'htb-<machine>' htb-<machine>-$(date +%Y%m%d).cast
```

- `-i 1` limits long periods of inactivity to one second in the recording.
- `-t` sets the terminal title to the target name.
- The date keeps repeated recordings on the same machine from overwriting one another.

When I need to review an entire session, I can replay it with:

```sh
asciinema cat htb-<machine>-<date>.cast
```

This is especially useful when I remember a command or result but did not capture it in my notes.

## Cleaning Up

After drafting a write-up or note, I provide both the cast and my initial notes to an AI agent. It helps identify commands and observations worth keeping, while filtering out typos, trial-and-error, and unrelated output.  