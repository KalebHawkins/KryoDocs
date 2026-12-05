---
title: Orion
date: 2026-12-04
description: A vulnerable Craft CMS install exposes application secrets, which lead to an SSH account and a local Telnet misconfiguration.
kind: machine
os: linux
difficulty: easy
retired: true
draft: false
tags: [linux, craft-cms, cve-2025-32432, credential-reuse, telnet, privilege-escalation]
map:
  - { node: "attacker", detail: "orion.htb", as: attacker }
  - { node: ":80 · nginx", detail: "Craft CMS 5.6.16 → www-data", as: foothold, via: "CVE-2025-32432" }
  - { node: "MariaDB", detail: "application config and admin password hash", as: svc, via: "readable .env" }
  - { node: "adam", detail: "database password reused for SSH", as: user, via: "offline hash recovery" }
  - { node: "root", detail: "local Telnet login mishandles USER", as: root, via: "login option injection" }
mapcaption: "Craft CMS gives www-data access to the app configuration; the database leads to Adam, and Telnet's local login path leads to root."
---

Orion runs Craft CMS 5.6.16 behind nginx. The CMS version was vulnerable to an unauthenticated remote code execution issue. From the web process, the application configuration exposed database access. A user password recovered from the database also worked over SSH. Root came from a local Telnet login misconfiguration.

Credential values, password hashes, and flags are redacted.

## Recon

A full TCP scan found only SSH and HTTP:

```
sudo nmap -oA nmap -sS -T4 -p- 10.129.244.146
```

```
PORT   STATE SERVICE
22/tcp open  ssh
80/tcp open  http
```

Version detection identified OpenSSH 8.9p1 and nginx 1.18.0 on Ubuntu. The HTTP service redirected to `orion.htb`, so I added that hostname to my hosts file before continuing:

```
sudo nmap -sV -sC -p 22,80 10.129.244.146
```

```
PORT   STATE SERVICE VERSION
22/tcp open  ssh     OpenSSH 8.9p1 Ubuntu 3ubuntu0.15
80/tcp open  http    nginx 1.18.0 (Ubuntu)
```

WhatWeb against the IP showed the redirect to `orion.htb`; the hostname did not resolve until I added it locally. After that, WhatWeb identified Craft CMS. Directory discovery found `/admin`, which redirected to `/admin/login`, and `/assets`.

```
whatweb 10.129.244.146
whatweb http://orion.htb/
gobuster dir -u http://orion.htb/ -w /usr/share/wordlists/seclist/Discovery/Web-Content/common.txt
```

The relevant results were:

```
http://10.129.244.146 [302 Found] RedirectLocation[http://orion.htb/]
http://orion.htb/ [200 OK] PoweredBy[CraftCMS] Title[Orion Telecom]
admin   [302] [--> http://orion.htb/admin/login]
assets  [301] [--> http://orion.htb/assets/]
```

The login page showed the exact CMS version.

![Orion Telecom contact page](contact-page.png)

![Craft CMS admin login showing version 5.6.16](admin-login.png)

## Research

Craft's admin page identified version 5.6.16. `searchsploit craft cms` returned an entry for Craft CMS 5.6.16 RCE, and Metasploit search listed the Craft CMS pre-auth image-transform RCE module.

[CVE-2025-32432](https://nvd.nist.gov/vuln/detail/CVE-2025-32432) affects Craft CMS 5.x before 5.6.17 and allows unauthenticated remote code execution. The target's version fell within that range. The check in the module was useful because it confirmed the version-based lead against the running service instead of relying on the banner alone.

## Foothold

I selected the Craft CMS pre-auth RCE module and configured it for `orion.htb` and my listener. The automatic check reported that the target was vulnerable and disclosed PHP's `session.save_path`, `/var/lib/php/sessions`. The module then injected a stub and triggered it. The successful run opened a Meterpreter session as `www-data`.

After opening a shell, `id` confirmed that code was running as the web-server account, not root:

```
www-data@orion:~/html/craft$ id
uid=33(www-data) gid=33(www-data) groups=33(www-data)
```

The prompt placed me in `~/html/craft`, the Craft application directory. I upgraded the shell to an interactive Bash session so the database client would work normally:

```
www-data@orion:~/html/craft$ script /dev/null -c /bin/bash
Script started, output log file is '/dev/null'.
```

The directory listing showed that `.env` was owned by `www-data` and readable:

```
-rw-rw-r-- 1 www-data www-data 718 ... .env
```

The relevant `.env` settings were:

```
CRAFT_ENVIRONMENT=dev
CRAFT_DEV_MODE=true
CRAFT_ALLOW_ADMIN_CHANGES=true
CRAFT_DB_DRIVER=mysql
CRAFT_DB_SERVER=127.0.0.1
CRAFT_DB_PORT=3306
CRAFT_DB_DATABASE=orion
CRAFT_DB_USER=root
CRAFT_DB_PASSWORD=<redacted>
```

The Craft security key is redacted too.

## Lateral Movement

Using the connection details from `.env`, I connected to MariaDB 10.6.23 on `127.0.0.1:3306`. The server listed an `orion` database, which contained 66 Craft tables. The `users` table had one admin account:

```
username: admin
email:    adam@orion.htb
password: bcrypt hash [redacted]
```

I copied the single hash to a local `hash.txt` file and recovered its password offline with John the Ripper. The hash and recovered password are omitted. That password was also Adam's SSH password, so the database finding provided the next login.

After connecting over SSH as Adam, I checked the account and read the user flag:

```
adam@orion:~$ id
uid=1000(adam) gid=1000(adam) groups=1000(adam)

adam@orion:~$ cat user.txt
<redacted>
```

## Root

Adam's `netstat -antl` output showed a Telnet service listening on loopback at `127.0.0.1:23`. It was not exposed in the external Nmap scan. The same output showed MariaDB on `127.0.0.1:3306`, while SSH and HTTP listened on all interfaces:

```
127.0.0.1:23    0.0.0.0:*    LISTEN
127.0.0.1:3306  0.0.0.0:*    LISTEN
0.0.0.0:80      0.0.0.0:*    LISTEN
0.0.0.0:22      0.0.0.0:*    LISTEN
```

I checked the local Telnet client version and its man page. The login option sends the supplied username in the Telnet `USER` environment variable when the server supports `NEW-ENVIRON`. That explained how the local Telnet service received the value. On this host the value was not treated as a plain username: the login program interpreted it as options and allowed root to log in without the normal password check. I have not included the crafted value or the command that triggers it.

The resulting shell was root:

```
root@orion:~# id
uid=0(root) gid=0(root) groups=0(root)

root@orion:~# cat root.txt
<redacted>
```

## Notes

- The target IP changed during the recorded session. I used the `orion.htb` hostname for the web service and the current machine address for each connection.
- The Craft configuration exposed database credentials to the web-server account. A password hash in the Craft user table connected that foothold to Adam's SSH account.
- The Telnet service was bound to loopback. The root issue was the server-side handling of the supplied `USER` value, not a general vulnerability in Telnet.
