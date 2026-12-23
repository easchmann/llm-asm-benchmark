# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each t in 0..q-1:
#   idx[t] = smallest i in 0..n such that i == n or sorted[i] >= keys[t]
#
# System V AMD64: n in rdi, sorted in rsi, q in rdx, keys in rcx, idx in r8
    .text
    .globl lower_bound
lower_bound:
.Lkey_loop:
    testq   %rdx, %rdx
    jz      .Ldone

    movq    (%rcx), %r10        # r10 = key = keys[t]
    xorl    %r11d, %r11d        # r11 = lo = 0
    movq    %rdi, %rax          # rax = hi = n

.Lsearch:
    cmpq    %rax, %r11          # lo < hi ?
    jae     .Lstore

    leaq    (%r11,%rax), %r9    # mid = lo + hi (cannot overflow: both <= n)
    shrq    $1, %r9             # mid = (lo + hi) >> 1

    cmpq    %r10, (%rsi,%r9,8)  # sorted[mid] vs key, signed comparison
    jl      .Llow               # sorted[mid] < key  ->  lo = mid + 1

    movq    %r9, %rax           # else hi = mid
    jmp     .Lsearch

.Llow:
    leaq    1(%r9), %r11
    jmp     .Lsearch

.Lstore:
    movq    %r11, (%r8)         # idx[t] = lo
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jmp     .Lkey_loop

.Ldone:
    ret
