# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# For each key t: idx[t] = min{ i in [0, n] : i == n or sorted[i] >= keys[t] }

    .text
    .globl lower_bound
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    je      .Ldone
    # n >= 1 per contract, but guard anyway
    testq   %rdi, %rdi
    jne     .Linit
    # n == 0: result is 0 for every key
    xorl    %r10d, %r10d
.Lzero_fill:
    movq    %r10, (%r8)
    addq    $8, %r8
    addq    $8, %rcx
    decq    %rdx
    jne     .Lzero_fill
    ret
.Linit:
.Lkey_loop:
    # load key
    movq    (%rcx), %r10            # r10 = key
    xorl    %r11d, %r11d            # r11 = lo = 0
    movq    %rdi, %rax              # rax = hi = n
.Lsearch:
    cmpq    %rax, %r11
    jae     .Lsearch_done           # while (lo < hi)
    # mid = (lo + hi) >> 1   (lo + hi <= n + n, no overflow)
    leaq    (%r11,%rax), %r9
    sarq    $1, %r9                 # mid >= 0, arithmetic shift == logical here
    # compare sorted[mid] < key (signed)
    cmpq    %r10, (%rsi,%r9,8)
    jge     .Lgeq                   # sorted[mid] >= key -> hi = mid
    leaq    1(%r9), %r11            # lo = mid + 1
    jmp     .Lsearch
.Lgeq:
    movq    %r9, %rax               # hi = mid
    jmp     .Lsearch
.Lsearch_done:
    # if n == 0 handled separately; here lo in [0, n], store it
    movq    %r11, (%r8)
    addq    $8, %r8
    addq    $8, %rcx
    decq    %rdx
    jne     .Lkey_loop
.Ldone:
    ret
    .section .note.GNU-stack,"",@progbits
