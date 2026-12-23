---
title: Baby
date: 2026-12-23
description: Anonymous LDAP access exposes an initial credential; SeBackupPrivilege leads from a domain user to Administrator.
kind: machine
os: windows
difficulty: easy
retired: true
draft: false
tags: [windows, active-directory, ldap, winrm, sebackupprivilege]
map:
  - { node: "attacker", detail: "10.10.15.124", as: attacker }
  - { node: ":389 · LDAP", detail: "Anonymous directory reads expose an initial credential", as: foothold, via: "directory disclosure" }
  - { node: "Caroline.Robinson · WinRM", detail: "Account requires a password change", as: user, via: "account recovery" }
  - { node: "SeBackupPrivilege", detail: "Permits access to protected domain-controller files", as: user, via: "backup privilege" }
  - { node: "NTDS + SYSTEM", detail: "Offline credential recovery", as: root, via: "backup data" }
  - { node: "Administrator", detail: "Domain administrator access", as: root }
mapcaption: "An exposed LDAP description opens the way to a domain account; its backup privilege exposes the credentials needed for Administrator."
---

Baby is an Active Directory domain controller. Anonymous LDAP access exposed user information and an initial password in an account description. After identifying an account that accepted it but required a password change, I established a WinRM session and found that the account had `SeBackupPrivilege`. That privilege provided the route to sensitive domain-controller data and, ultimately, Administrator.

## Recon

The full TCP scan showed the services expected on a domain controller: DNS, Kerberos, LDAP, SMB, the global catalog, and Windows Remote Management. The RDP response identified the host as `BABYDC`, in the `baby.vl` domain, running Windows Server 2022 (build 20348).

```
nmap -sV -sC -oA nmap -Pn -p- <TARGET>
```

The services that shaped the next steps were:

```
53/tcp    open  domain
88/tcp    open  kerberos-sec
389/tcp   open  ldap
445/tcp   open  microsoft-ds
3268/tcp  open  ldap
3389/tcp  open  ms-wbt-server
5985/tcp  open  http
```

LDAP was accessible without credentials. A directory search returned user names and their `description` attributes:

```
nmap -p 389 --script ldap-search -Pn <TARGET>
ldapsearch -x -H ldap://<TARGET> -b "dc=baby,dc=vl" | grep -E '(sAMAccountName|description)'
```

Teresa.Bell's description contained an initial password, showing that ordinary profile text held authentication data. I used that clue to validate the listed accounts. The domain reported `STATUS_PASSWORD_MUST_CHANGE` for `Caroline.Robinson`. That is different from a bad-password response: the credential was accepted, but the account had to change its password before continuing.

After completing the required password change, the account could authenticate over WinRM. I connected as Caroline and found the user flag on her desktop:

```
evil-winrm -i <TARGET> -u Caroline.Robinson -p '<redacted>'
Set-Location C:\Users\Caroline.Robinson\Desktop
Get-Content user.txt
<redacted>
```

## Caroline's backup privilege

Before looking for another vulnerability, I checked the privileges attached to the shell:

```
whoami /priv
```

The output showed `SeBackupPrivilege` enabled. This is a powerful right on a domain controller: backup operations can read protected files even when normal file permissions would deny access. It does not make Caroline a Domain Admin by itself, but it changes what data her account can reach.

I used the backup right with a volume shadow copy to obtain `ntds.dit` and the SYSTEM registry hive. The database contains the domain credential records; the hive provides the boot key needed to recover their hashes offline.

Offline analysis exposed the Administrator account's NTLM hash. I used it for pass-the-hash authentication to WinRM as the built-in domain Administrator.

## Administrator

The Administrator session confirmed the built-in account and its group memberships:

```
whoami /all
baby\administrator S-1-5-21-1407081343-4001094062-1444647654-500
BABY\Domain Admins
BUILTIN\Administrators
```

From that session, I read `root.txt` on the Administrator desktop:

```
Get-Content C:\Users\Administrator\Desktop\root.txt
<redacted>
```

## Takeaways

- Anonymous LDAP access should not expose sensitive account attributes. Passwords and temporary credentials do not belong in directory descriptions.
- An account-change requirement can reveal that a credential is valid while preventing immediate use; the required change still needs to be treated as an account compromise.
- `SeBackupPrivilege` on a domain controller can expose the directory database and SYSTEM hive. Keep this privilege narrowly assigned and monitor its use.
- Protecting domain credential material requires protecting the domain controller and its backups, not only enforcing file ACLs.
