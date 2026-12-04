---
title: Impossible Password
date: 2026-12-03
description: A stripped 64-bit ELF hides the first key in strings and an XOR-encoded flag in main.
kind: challenge
os: linux
difficulty: easy
retired: true
tags: [linux, reverse engineering, xor, assembly, radare2]
draft: false
---

Impossible Password is a small Linux reverse-engineering challenge. The first prompt repeats any input and exits unless it receives a key embedded in the binary. The second prompt generates a random comparison value, but the real answer is a 20-byte array hidden in `main` and decoded with a single XOR key.

## Recon

Start with `file` to identify the executable:

```
file impossible_password.bin
impossible_password.bin: ELF 64-bit LSB executable, x86-64, dynamically linked, stripped
```

It is a 64-bit x86-64 ELF for Linux. The binary is stripped, so function names and variable names are unavailable.

Running it shows that the first prompt accepts and repeats arbitrary input:

```
./impossible_password.bin
* test
[test]
```

The next step is to inspect printable strings:

```
strings ./impossible_password.bin
```

```
# ... SNIP
SuperSeKretKey
%20s
# ... SNIP
```

`SuperSeKretKey` stands out as the likely first-stage password:

```
./impossible_password.bin
* SuperSeKretKey
[SuperSeKretKey]
**
```

The first stage accepts the key and reveals a second prompt. Entering the key here fails, so the second password has to come from the binary.

## Reverse Engineering

Useful tools include Radare2, Ghidra, IDA, `gdb`, and `ltrace`. The goal is to locate the second prompt, find the value it compares against, and identify any transformation applied to the supplied password.

`ltrace` confirms that the first key is checked with `strcmp`, then exposes the second comparison:

```
ltrace ./impossible_password.bin
printf("* ")                                                   = 2
__isoc99_scanf(0x400a82, 0x7ffd9fe24340, 0, 0* SuperSeKretKey
)                            = 1
printf("[%s]\n", "SuperSeKretKey"[SuperSeKretKey]
)                                        = 17
strcmp("SuperSeKretKey", "SuperSeKretKey")                    = 0
printf("** ")                                                  = 3
__isoc99_scanf(0x400a82, 0x7ffd9fe24340, 0, 0** test
)                            = 1
time(nil)                                                      = ...
srand(...)                                                      = <void>
malloc(21)                                                      = ...
rand()                                                          = ...
# ...
strcmp("test", "...")                                          = -28
```

The second prompt calls a function that generates an answer for comparison. It does not make this array obvious, so open the executable in Radare2:

```
r2 ./impossible_password.bin
[0x004006a0]> aaa
[0x004006a0]> afl
0x004005f0    1      6 sym.imp.putchar
0x00400600    1      6 sym.imp.printf
0x00400610    1      6 sym.imp.__libc_start_main
0x00400620    1      6 sym.imp.srand
0x00400630    1      6 sym.imp.strcmp
0x00400650    1      6 sym.imp.time
0x00400660    1      6 sym.imp.malloc
0x00400670    1      6 sym.imp.__isoc99_scanf
0x00400680    1      6 sym.imp.exit
0x00400690    1      6 sym.imp.rand
0x0040085d    5    283 main
0x0040078d    7    208 fcn.0040078d
0x00400978    5     96 fcn.00400978
```

Examine `main`:

```
[0x004006a0]> s main
[0x0040085d]> pdf
```

The disassembly reveals a 20-byte array on the stack at `[var_40h]`:

```
mov byte [var_40h], 0x41    ; 'A'
mov byte [var_3fh], 0x5d    ; ']'
mov byte [var_3eh], 0x4b    ; 'K'
mov byte [var_3dh], 0x72    ; 'r'
mov byte [var_3ch], 0x3d    ; '='
mov byte [var_3bh], 0x39    ; '9'
mov byte [var_3ah], 0x6b    ; 'k'
mov byte [var_39h], 0x30    ; '0'
mov byte [var_38h], 0x3d    ; '='
mov byte [var_37h], 0x30    ; '0'
mov byte [var_36h], 0x6f    ; 'o'
mov byte [var_35h], 0x30    ; '0'
mov byte [var_34h], 0x3b    ; ';'
mov byte [var_33h], 0x6b    ; 'k'
mov byte [var_32h], 0x31    ; '1'
mov byte [var_31h], 0x3f    ; '?'
mov byte [var_30h], 0x6b    ; 'k'
mov byte [var_2fh], 0x38    ; '8'
mov byte [var_2eh], 0x31    ; '1'
mov byte [var_2dh], 0x74    ; 't'
```

The array is passed to `fcn.00400978` after the second `strcmp`:

```
mov edi, 0x14               ; 20
call fcn.0040078d
...
lea rax, [var_40h]
call fcn.00400978
```

If the comparison succeeds, `main` calls the second function. Inspect it:

```
[0x0040085d]> s fcn.00400978
[0x00400978]> pdf
mov qword [var_8h], rax
mov byte [var_dh], 9
mov dword [var_ch], 0
```

The function sets `[var_dh]` to `9` and `[var_ch]` to a loop counter. It then XORs each byte in the array with `9`:

```
movzx eax, byte [rax]
xor al, byte [var_dh]
movsx eax, al
mov edi, eax
call sym.imp.putchar
```

The loop runs through 20 bytes and prints the result:

```
cmp eax, 0x13               ; 19
jle 0x400999
mov edi, 0xa                ; newline
call sym.imp.putchar
```

## Decoding the Answer

The bytes can be decoded from Bash:

```
bytes=(
    0x41 0x5d 0x4b 0x72 0x3d 0x39 0x6b 0x30 0x3d 0x30
    0x6f 0x30 0x3b 0x6b 0x31 0x3f 0x6b 0x38 0x31 0x74
)

key=9

for b in "${bytes[@]}"; do
    xor_val=$(( b ^ key ))
    printf "\x$(printf '%x' $xor_val)"
done

echo
```

The same operation works in PowerShell:

```
$bytes = @(
    0x41, 0x5d, 0x4b, 0x72, 0x3d, 0x39, 0x6b, 0x30, 0x3d, 0x30,
    0x6f, 0x30, 0x3b, 0x6b, 0x31, 0x3f, 0x6b, 0x38, 0x31, 0x74
)

$key = 9

$decoded = ($bytes | ForEach-Object {
    [char]($_ -bxor $key)
}) -join ''

Write-Output $decoded
```

Both commands output the second-stage password:

```
<redacted>
```

Submit the first key at `*`, then submit that decoded value at `**`.

## Loot

The challenge returns the flag after the second comparison succeeds:

```
<redacted>
```

## Notes

- `file` confirms that the challenge is a 64-bit Linux ELF and a stripped binary.
- `strings` exposes the first-stage credential, `SuperSeKretKey`, without requiring disassembly.
- The second prompt requires analysis rather than guessing: the answer is an XOR-decoded array stored in `main`.
- Stripped binaries remain solvable through control-flow and instruction analysis. Missing symbol names only make function boundaries harder to identify.
