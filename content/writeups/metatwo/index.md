---
title: MetaTwo
date: 2026-12-22
description: Two WordPress flaws expose account and configuration data, leading through FTP and Passpie to root.
kind: machine
os: linux
difficulty: easy
retired: true
draft: false
tags: [linux, wordpress, sql-injection, xxe, cve-2022-0739, cve-2021-29447, passpie, gpg]
map:
  - { node: "attacker", detail: "metapress.htb", as: attacker }
  - { node: ":80 · WordPress", detail: "BookingPress 1.0.10 → account hashes", as: foothold, via: "CVE-2022-0739" }
  - { node: "WordPress media", detail: "WAV upload → local file read", as: svc, via: "CVE-2021-29447" }
  - { node: ":21 · ProFTPD", detail: "mailer configuration → jnelson credentials", as: svc, via: "reused credentials" }
  - { node: "jnelson", detail: "Passpie GPG key recovered with John", as: user, via: "offline key recovery" }
  - { node: "root", detail: "Passpie entry reused for su", as: root, via: "credential reuse" }
mapcaption: "A vulnerable WordPress plugin starts the chain; credentials recovered from the app and Passpie vault carry it to root."
---

MetaTwo chains several exposures on a WordPress site. BookingPress has an unauthenticated SQL injection that exposes account hashes. Cracking a WordPress password made the authenticated media workflow available; a WAV upload then provided a local file-read path to the application configuration. FTP and a mailer script led to SSH as `jnelson`, whose encrypted Passpie entries held the root password.

The bundle includes a curated excerpt of the original terminal recording. Passwords, hashes, GPG key material, and flags are redacted.

**John the Ripper was used to crack the GPG key protecting Passpie, but the John command and its output were not captured in the original recording.** That gap is marked in the cast and described here from my notes; I did not reconstruct or substitute commands for it.

## Recon

The full TCP scan found FTP, SSH, and HTTP. HTTP redirected to `metapress.htb`; I added the hostname locally and WhatWeb identified WordPress 5.6.2.

```
nmap -p- -Pn -sV -sC -oA nmap 10.129.228.95
whatweb 10.129.228.95
```

The relevant service results were:

```
21/tcp open  ftp?
22/tcp open  ssh     OpenSSH 8.4p1 Debian 5+deb11u1
80/tcp open  http    nginx 1.18.0
```

The WordPress version and plugin inventory came from:

```
wpscan --url http://metapress.htb --enumerate p
```

WPScan identified BookingPress Appointment Booking 1.0.10. That version is affected by [CVE-2022-0739](https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2022-0739): BookingPress versions before 1.0.11 fail to sanitize POST data before using it in a dynamically constructed SQL query. The vulnerable `bookingpress_front_get_category_services` AJAX action is available without authentication, making this an unauthenticated SQL injection. WPScan rates it CVSS 8.6 (High); the issue is fixed in 1.0.11. See the [WPScan advisory](https://wpscan.com/vulnerability/388cd42d-b61a-42a4-8604-99b812db2357/) and the [plugin fix](https://plugins.trac.wordpress.org/changeset/2684789/).

## BookingPress SQL injection

The public WordPress AJAX endpoint was the first working lead. I sent a version-fingerprint query through the vulnerable `total_service` parameter; the exploit expression is redacted here:

```
curl -i 'http://metapress.htb/wp-admin/admin-ajax.php' \
  --data 'action=bookingpress_front_get_category_services&total_service=<SQLi payload redacted>'
```

The response was HTTP 200 and reflected the selected values in the service fields:

```
bookingpress_service_id:       10.5.15-MariaDB-0+deb11u1
bookingpress_category_id:      Debian 11
bookingpress_service_name:     debian-linux-gnu
```

This confirmed that the request reached the database and that the result was returned through the plugin's JSON response. I also saved the request to `sql.req` and used sqlmap to confirm the injection:

```
sqlmap -r sql.req --batch
```

sqlmap identified `total_service` as injectable with a MySQL time-based technique and recognized the backend as MariaDB. I then used the same vulnerable action to retrieve the WordPress account records. There were hashes for `admin` and `manager`; their values are redacted.

```
cat hash
admin:<hash redacted>
manager:<hash redacted>
hashcat -a 0 hash -m 400 /usr/share/wordlists/rockyou.txt
```

Hashcat recovered a WordPress password offline. I used the recovered credential to access the authenticated WordPress media workflow. The password and hashes are omitted.

## WordPress foothold

The second vulnerability was [CVE-2021-29447](https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2021-29447), an authenticated XXE in WordPress's Media Library. WordPress versions 5.6 through 5.7 were affected when running on PHP 8; the vulnerable audio metadata parser could resolve external XML entities while processing WAVE files. A user who could upload media could trigger the issue. The target was WordPress 5.6.2, and the HTTP response disclosed PHP 8.0.24, so both version conditions matched. WPScan rates the issue CVSS 7.5 (High); the 5.6 branch fix shipped in WordPress 5.6.3. See the [WPScan advisory](https://wpscan.com/vulnerability/cbbe6c17-b24e-4be4-8937-c78472a138b5/) and the [official WordPress 5.7.1 security release](https://wordpress.org/news/2021/04/wordpress-5-7-1-security-and-maintenance-release/).

The cracked WordPress account had the media-upload capability needed to reach this path. I prepared `payload.wav` with XML metadata and an external DTD in `evil.dtd`. Processing the WAVE file resolved the external entity and returned local file contents. I confirmed the behavior against `/etc/passwd`, then read the WordPress configuration and recovered the FTP settings from it. The WAV/DTD contents and file-read payload are not reproduced.

The cast records the temporary HTTP server used during this work:

```
python3 -m http.server 8083
```

The important result was the configuration disclosure, not the particular payload syntax: it provided the account details required to reach FTP.

## FTP and SSH

Using the FTP settings from the WordPress configuration, I logged into ProFTPD and found a `mailer` directory. I downloaded its mailer script:

```
ftp 10.129.228.95
ftp> ls
ftp> cd mailer
ftp> ls
ftp> get send_email.php
```

The script's SMTP configuration named `jnelson@metapress.htb` and contained a password. I omit the secret, but the same credential worked for SSH:

```
cat send_email.php
ssh jnelson@10.129.228.95
```

After logging in, I confirmed the account and read the user flag; the flag itself is omitted:

```
jnelson@meta2:~$ cat user.txt
<redacted>
```

This credential reuse connected the WordPress and FTP foothold to a host account.

## Passpie and root

`jnelson`'s home directory contained Passpie's encrypted records and GPG key material. The cast captures the inspection commands:

```
ls -la .passpie/
cat .passpie/.config
ls -la .passpie/.keys
cat .passpie/.keys
```

**The recording stops short of the John step:** I used John the Ripper offline to crack the GPG key's passphrase, then used Passpie to unlock the stored entries. One entry provided the root account password. The original cast contains no John command or output, so none has been added; the key, passphrase, Passpie output, and root password are redacted.

Using the recovered credential with `su` opened a root shell:

```
jnelson@meta2:~$ su - root
root@meta2:~#
root@meta2:~# cat root.txt
<redacted>
```

## Takeaways

- BookingPress 1.0.10 was below the 1.0.11 fix for CVE-2022-0739. Because the vulnerable AJAX action did not require a WordPress session, the SQL injection exposed account hashes before authentication.
- WordPress 5.6.2 on PHP 8 was also affected by CVE-2021-29447. The authenticated WAVE upload path turned the media-library XXE into local file disclosure and exposed configuration needed for FTP.
- Credentials were reused between the mailer configuration and SSH, and again between Passpie and root. Encrypting a password store does not help if the corresponding private key and passphrase can be recovered from the same account.
