---
title: Remote
date: 2026-12-25
description: An exposed NFS backup reveals Umbraco credentials; an authenticated code-execution flaw and a TeamViewer weakness lead to SYSTEM.
kind: machine
os: windows
difficulty: easy
retired: true
draft: false
tags: [windows, nfs, umbraco, remote-code-execution, cve-2019-18988, teamviewer]
map:
  - { node: "attacker", detail: "10.10.15.124", as: attacker }
  - { node: ":2049 · NFS", detail: "site_backups exposes the Umbraco web root", as: foothold, via: "anonymous file access" }
  - { node: "Umbraco 7.12.4", detail: "database password hash unlocks the administrator area", as: user, via: "offline password recovery" }
  - { node: "IIS AppPool", detail: "XSLT Visualizer yields command execution", as: user, via: "authenticated RCE" }
  - { node: "TeamViewer 7", detail: "stored password is recoverable from the registry", as: user, via: "CVE-2019-18988" }
  - { node: "Administrator", detail: "recovered credential opens an administrative shell", as: root, via: "SMB service execution" }
  - { node: "NT AUTHORITY\\SYSTEM", detail: "psexec service shell", as: root }
mapcaption: "A readable Umbraco backup leads to an authenticated web shell; a recoverable TeamViewer password turns that foothold into SYSTEM access."
---

Remote exposes a readable NFS backup of its Umbraco site. The application database supplied an administrator credential, which opened an authenticated code-execution path through Umbraco's XSLT Visualizer. From the resulting IIS application-pool shell, I recovered a TeamViewer password stored in the registry and reused it to obtain an administrative shell.

## Recon

The full TCP scan identified FTP, HTTP, SMB, RPC/NFS, and WinRM. FTP allowed anonymous login but did not expose useful files. The web server hosted the Acme Widgets site; the NFS service on port 2049 provided the more important lead.

```
nmap -sC -sV -Pn -p- -oA nmap 10.129.230.172
```

```
21/tcp    open  ftp           Microsoft ftpd
80/tcp    open  http          Microsoft HTTPAPI httpd 2.0
111/tcp   open  rpcbind
445/tcp   open  microsoft-ds
2049/tcp  open  nlockmgr
5985/tcp  open  http          Microsoft HTTPAPI httpd 2.0
```

NFS enumeration showed a `site_backups` directory containing the Umbraco web root, including `App_Data`, `Config`, and `Web.config`. This was enough to work offline with the application files rather than attacking the public site blindly.

## Umbraco credentials

The site was Umbraco 7.12.4. The `Web.config` connection string pointed to the SQL CE database at `App_Data\Umbraco.sdf`. Inspecting that database revealed an administrator account and its password hash. I recovered the password offline, then used it to sign in to the back office.

![The Umbraco login page with the administrator username](umbraco-login.png)

![The back office identifies Umbraco version 7.12.4](umbraco-version.png)

## Authenticated code execution

The exploit path was the authenticated XSLT Visualizer at `/umbraco/developer/Xslt/xsltVisualize.aspx`. Umbraco 7.12.4 allowed an administrator to submit XSLT containing an `msxsl:script` block, which could invoke .NET process creation. The behavior is documented in [Exploit-DB entry 46153](https://www.exploit-db.com/exploits/46153); this is an authenticated Umbraco issue, not CVE-2019-18988.

I adapted the proof of concept to use the recovered administrator account and execute a command that fetched a PowerShell script from my host. Once the listener received the connection, `whoami /all` identified the shell as `iis apppool\defaultapppool`. The user flag was on the public desktop:

```
whoami /all
User Name
--------
iis apppool\defaultapppool

type C:\Users\Public\Desktop\user.txt
<redacted>
```

## TeamViewer to SYSTEM

The IIS shell could read the TeamViewer 7 configuration under `HKLM:\SOFTWARE\WOW6432Node\TeamViewer\Version7`. Its `SecurityPasswordAES` value was encrypted, but TeamViewer 7 used a fixed AES-128-CBC key and IV. The weakness is tracked as [CVE-2019-18988](https://www.cve.org/CVERecord?id=CVE-2019-18988); the [technical analysis](https://whynotsecurity.com/blog/teamviewer/) describes the decryption method.

Decrypting the registry value recovered a TeamViewer password that was also valid for the local Administrator account. I used it with Impacket's `psexec.py`, which created a service and returned an administrative command shell:

```
psexec.py 'Administrator:<redacted>@10.129.230.172'
```

From that shell, the root flag was readable on the Administrator desktop:

```
type C:\Users\Administrator\Desktop\root.txt
<redacted>
```

## Takeaways

- NFS exports should not make production web roots and application databases readable to unauthenticated clients.
- Umbraco credentials stored in the database should use strong, unique passwords, and administrators should not reuse them for other services.
- Authenticated application features that evaluate user-supplied scripts can become server-side code-execution paths; restrict access and keep the CMS patched.
- TeamViewer 7's recoverable registry password demonstrates why old remote-access software and reused credentials need to be removed and rotated.
