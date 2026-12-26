# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# Computes for each t: idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }

.text
.globl lower_bound
.type  lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    jz      .Ldone

.Lkey_loop:
    movq    (%rcx), %r10        # r10 = current key
    xorl    %r11d, %r11d        # lo = 0
    movq    %rdi, %rax          # hi = n

.Lsearch:
    cmpq    %rax, %r11
    jae     .Lstore             # while (lo < hi)

    leaq    (%r11, %rax), %r9   # r9 = lo + hi (no overflow: lo,hi <= n < 2^63)
    shrq    $1, %r9             # mid = (lo + hi) >> 1 (logical shift)

    cmpq    %r10, (%rsi,%r9,8)
    jl      .Lmove_lo           # signed: sorted[mid] < key  ->  lo = mid + 1
    movq    %r9, %rax           # else hi = mid
    jmp     .Lsearch

.Lmove_lo:
    leaq    1(%r9), %r11        # lo = mid + 1
    jmp     .Lsearch

.Lstore:
    movq    %r11, (%r8)         # idx[t] = lo
    addq    $8, %rcx            # next key
    addq    $8, %r8             # next output slot
    decq    %rdx
    jnz     .Lkey_loop

.Ldone:
    ret
.size lower_bound, . - lower_bound
