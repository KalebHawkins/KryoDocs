---
title: Paper
date: 2026-12-23
description: An exposed WordPress draft leads to Rocket.Chat credentials; a Polkit flaw turns Dwight's shell into root.
kind: machine
os: linux
difficulty: easy
retired: true
draft: false
tags: [linux, wordpress, cve-2019-17671, rocket-chat, path-traversal, cve-2021-3560, polkit]
map:
  - { node: "attacker", detail: "10.129.136.31", as: attacker }
  - { node: ":80 · WordPress 5.2.3", detail: "private draft reveals chat invite", as: foothold, via: "CVE-2019-17671" }
  - { node: "Rocket.Chat · Recyclops", detail: "file scope escape exposes service credentials", as: user, via: "path traversal" }
  - { node: "dwight · SSH", detail: "reused credential opens a shell", as: user, via: "credential reuse" }
  - { node: "Polkit 0.115-6.el8", detail: "AccountsService authorization race", as: user, via: "CVE-2021-3560" }
  - { node: "root", detail: "new administrator account can sudo", as: root, via: "sudo" }
mapcaption: "A private WordPress draft reveals the chat invite; Recyclops exposes a reused SSH credential, and a local Polkit flaw completes the climb."
---

Paper chains an old WordPress information-disclosure issue into a Rocket.Chat bot with an overly broad file reader. A credential in the bot's environment was reused for SSH as `dwight`; the installed Polkit package then provided the local privilege-escalation path.

Flags are redacted.

## Recon

The full TCP scan found SSH, HTTP, and HTTPS. The web server initially showed the CentOS test page, but its response headers identified `office.paper` as the backend host. Using that name reached the WordPress site.

```
nmap -oA nmap -sV -sC -p- -Pn 10.129.136.31
```

```
PORT    STATE SERVICE  VERSION
22/tcp  open  ssh      OpenSSH 8.0
80/tcp  open  http     Apache httpd 2.4.37
443/tcp open  ssl/http Apache httpd 2.4.37
```

![The HTTP response exposes office.paper as the backend host](backend-header.png)

WhatWeb and WPScan identified WordPress 5.2.3 running on PHP 7.2.24:

```
whatweb http://office.paper
wpscan --url http://office.paper -e ap,at
```

![The Blunder Tiffin homepage on office.paper](homepage.png)

## The unpublished post

The version was a useful lead. WordPress 5.2.3 and earlier were affected by [CVE-2019-17671](https://nvd.nist.gov/vuln/detail/CVE-2019-17671), an issue that allowed unauthenticated viewing of posts that should not have been public. WordPress's [5.2.4 security release](https://wordpress.org/news/2019/10/wordpress-5-2-4-security-release/) describes the unauthenticated-post disclosure and lists 5.2.4 as the fix.

I used the vulnerable post-view path to find an unpublished draft. It explained that employees were moving to a private chat system and included a registration invite. That gave me the next hostname, `chat.office.paper`, and a way to register.

![The unpublished draft points to the new chat system](private-draft.png)

## Rocket.Chat and Recyclops

After registering, I read the chat history. Dwight's messages introduced a bot called Recyclops and explained that it could answer questions and read files from the Sales directory.

![The Rocket.Chat registration form with the password fields masked](chat-register.png)

![Chat messages identify Recyclops and explain how to ask it for help](chat-room.png)

![Recyclops describes its file feature and the intended Sales-directory scope](recyclops-help.png)

The file feature did not enforce that directory boundary. Recyclops returned files outside Sales, including Dwight's bot startup files and environment configuration.

![Recyclops returns local file contents from outside Sales](bot-file-read.png)

The environment file contained a Rocket.Chat credential that also worked over SSH:

```
ssh dwight@10.129.136.31
Password: <redacted>
```

The `id` output confirmed the account was an ordinary local user:

```
uid=1004(dwight) gid=1004(dwight) groups=1004(dwight)
```

Dwight's home directory contained the user flag:

```
cat user.txt
<redacted>
```

## Polkit to root

From the SSH shell, package enumeration showed:

```
rpm -qa polkit
polkit-0.115-6.el8.x86_64
```

This old Polkit build was the lead for [CVE-2021-3560](https://access.redhat.com/security/cve/CVE-2021-3560). Red Hat describes how the flaw could bypass authorization checks on D-Bus requests, allowing a local unprivileged user to gain administrator privileges.

On Paper, AccountsService account-creation and password-setting requests could race Polkit's authorization check, allowing an unprivileged user to create a local administrator account. I switched to that account and used its sudo rights to become root:

```
[dwight@paper ~]$ su - hacked
Password: <redacted>
[hacked@paper ~]$ sudo su -
[root@paper ~]#
```

The root flag was readable from the root shell:

```
cat root.txt
<redacted>
```

## Takeaways

- Keep WordPress current. An unpublished post is still exposed data if the post-visibility checks can be bypassed.
- Constrain bot file access to a canonicalized, explicitly allowed directory. A user-facing path option should not let the bot read its environment or neighboring home-directory files.
- Do not reuse service credentials for interactive accounts, and rotate any credential stored in a file reachable by the bot.
- Patch Polkit through the operating system vendor and limit which local accounts can perform administrator actions.
