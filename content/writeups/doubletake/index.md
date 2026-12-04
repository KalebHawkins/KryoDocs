---
title: DoubleTake
date: 2026-12-04
description: An OpenSSH authentication bypass gets into an Alpine container; a saved browser login and an archive-handling flaw lead to host root.
kind: machine
os: linux
difficulty: easy
retired: true
draft: false
tags: [linux, ssh, firefox, basic-auth, docker, privilege-escalation]
map:
  - { node: "attacker", detail: "10.10.15.124", as: attacker }
  - { node: ":22 · OpenSSH 10.6", detail: "Alpine container", as: foothold, via: "CVE-2026-123158" }
  - { node: "alpine", detail: "Firefox profile contains Bob's login", as: user, via: "saved credentials" }
  - { node: "bob", detail: "SSH and Zentara access", as: user, via: "credential reuse" }
  - { node: ":80 · nginx", detail: "Zentara · /deploy", as: svc, via: "Basic Auth" }
  - { node: "host root", detail: "/proc/1/root", as: root, via: "archive extraction" }
mapcaption: "The path goes through the app container: a saved login opens the deploy feature, and archive handling crosses into host root."
---

DoubleTake has SSH and an nginx site behind Basic Authentication. An OpenSSH bug gets a shell in the Alpine container. A Firefox profile there holds a login for the web app, and its archive deployment feature leads from the app container to host root.

Flags are redacted. HTB does not allow publishing them.

## Recon

A full TCP scan found SSH and HTTP:

```
sudo nmap -p- -oA nmap -sS 10.129.91.179
```

```
PORT   STATE SERVICE
22/tcp open  ssh
80/tcp open  http
```

Version detection identified OpenSSH 10.6 and nginx 1.24.0 on Ubuntu. The web service returned a Basic Authentication challenge with the realm `Zentara`:

```
sudo nmap -sV -sC -p 22,80 10.129.91.179
```

```
PORT   STATE SERVICE VERSION
22/tcp open  ssh     OpenSSH 10.6 (protocol 2.0)
80/tcp open  http    nginx 1.24.0 (Ubuntu)
| http-auth:
| HTTP/1.1 401 UNAUTHORIZED
|_ Basic realm=Zentara
```

## Research

The SSH banner was worth checking. [CVE-2026-123158](https://nvd.nist.gov/vuln/detail/CVE-2026-123158) affects OpenSSH before 10.6p2 on Linux systems using musl without PAM, when password authentication and the required account conditions are present. Alpine uses musl, and the [SSH-Hole write-up](https://sshhole.com/) explains the failure. The target accepted the Alpine login, confirming that this was the useful lead.

The nginx version sent me down a second path, but the banner alone did not establish a vulnerability. The CVE list in my notes was not tied to this Ubuntu package or its configuration, so I dropped it.

## Foothold

SSH returned the Alpine welcome message:

```
ssh alpine@10.129.91.179
```

The shell hostname was a container ID. The account and filesystem confirmed the foothold was inside the Alpine container:

```
7f906e0ee8ec:~$ id
uid=1000(alpine) gid=1000(alpine) groups=1000(alpine)
```

## Lateral Movement

The home directory contained a Firefox profile at `~/.mozilla/firefox/zentara.default`. Its `logins.json` entry was for the internal address `http://172.17.0.1` and the `Zentara` realm. Decoding the stored values revealed the username `bob` and a password. I have left the password out of the write-up.

The same login worked over SSH:

```
ssh bob@10.129.91.179
```

```
7f906e0ee8ec:~$ id
uid=1001(bob) gid=1001(bob) groups=1001(bob)

7f906e0ee8ec:~$ cat user.txt
<redacted>
```

## Web Application

The Basic Authentication prompt identifies the `Zentara` realm:

![Zentara Basic Authentication prompt](basic-auth.png)

After signing in with Bob's saved credentials, the status page showed a Docker 29.5.0 host and a running `zentara-alpine` workspace container:

![Zentara workspace container status](status.png)

The Deploy page accepts `.tar`, `.tar.gz`, and `.tar.xz` archives, along with a target workspace path:

![Zentara archive deployment page](deploy.png)

That upload feature was the route to root. The first archive, `plant.tar`, contained a statically compiled replacement at `usr/bin/xz`. The second, `trigger.tar.xz`, contained a single file named `t`:

```
tar -tf plant.tar
usr/bin/xz

tar -tf trigger.tar.xz
t
```

The commands use `$HTB_PASSWORD` for Bob's saved password; the value is not included here.

Upload the first archive to workspace `/`:

```
curl -u "bob:$HTB_PASSWORD" \
  -F 'archive=@plant.tar' \
  -F 'workspace=/' \
  http://10.129.91.179/deploy
```

The app reported success:

```
{"deployment":{"created_at":1796415344,"filename":"plant.tar","id":"dep-5709a2","size":819200,"status":"success","workspace":"/"},"status":"success"}
```

The second archive triggered server-side extraction in `/workspace`:

```
curl -u "bob:$HTB_PASSWORD" \
  -F 'archive=@trigger.tar.xz' \
  -F 'workspace=/workspace' \
  http://10.129.91.179/deploy
```

That request returned HTTP 500, but the listener still received a shell.

## Root

The replacement `xz` was a static helper. During extraction it mounted proc and changed its root to `/proc/1/root`, reaching the host filesystem from the container. It then opened a shell as host root. The helper's reverse-shell source is not reproduced here.

The listener confirmed the result:

```
root@doubletake:/# id
uid=0(root) gid=0(root) groups=0(root)

root@doubletake:/root# cat root.txt
<redacted>
```

## Notes

- The OpenSSH banner was only a lead; the Alpine environment and successful login confirmed the SSH path.
- The browser profile connected the container foothold to both Bob's SSH account and the authenticated web app.
- The deploy endpoint's server-side archive handling was the final boundary. The 500 response did not mean the upload had failed; the listener showed the helper had run.
