# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64, GNU assembler, AT&T syntax.
# rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Phase A: zero hist (AVX 32-byte stores for the bulk, scalar for the tail).
# Phase B: counting loop, one element at a time, in-place memory increment.
#
# No AVX-512 is used (scatters/gathers are unavailable without it anyway),
# so vectorization only pays off for zeroing hist.

    .text
    .globl histogram
    .type  histogram, @function
histogram:
    push   %rbx
    push   %r12
    push   %r13

    mov    %rcx, %r12              # r12 = hist base (persist)
    mov    %rsi, %rbx              # rbx = data pointer (walking)
    lea    (%rsi,%rdi,8), %r13     # r13 = one-past-the-end of data

    # ---------------- Phase A: zero hist ----------------
    vpxor  %xmm0, %xmm0, %xmm0     # ymm0 = 0

    mov    %rdx, %r8               # r8 = nbins
    and    $-4, %r8                # full longs covered by 4-long vectors
    jz     .Lzero_tail
    lea    (%r12,%r8,8), %r9       # r9 = end of the vector-zeroed region
.Lzero_vec:
    vmovups %ymm0, (%r12)          # hist is only 8-byte aligned -> unaligned
    add    $32, %r12
    cmp    %r9, %r12
    jb     .Lzero_vec

.Lzero_tail:
    mov    %rdx, %r8               # r8 = nbins
    and    $3, %r8                 # leftover longs (0..3)
    jz     .Lcount
.Lzero_tail_loop:
    movq   $0, (%r12)
    add    $8, %r12
    dec    %r8
    jnz    .Lzero_tail_loop

    # ---------------- Phase B: counting loop ----------------
.Lcount:
    cmp    %r13, %rbx
    jae    .Ldone
.Lcount_loop:
    mov    (%rbx), %rax            # value = data[i], guaranteed in [0, nbins-1]
    incq   (%r12,%rax,8)           # hist[value]++
    add    $8, %rbx
    cmp    %r13, %rbx
    jb     .Lcount_loop
.Ldone:
    vzeroupper
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
