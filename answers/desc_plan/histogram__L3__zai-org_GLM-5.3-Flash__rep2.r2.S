# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64, GNU assembler, AT&T syntax.
# rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Phase A: zero hist (AVX 32-byte stores for the bulk, scalar for the tail).
#          The scalar tail continues at the byte offset 8*(nbins & -4),
#          i.e. right after the vector-zeroed region -- it must NOT restart
#          at the hist base, otherwise the leftover elements stay garbage.
# Phase B: counting loop, one element at a time, in-place memory increment
#          at hist + 8*value.
#
# No AVX-512 is used; vector machinery is only useful for zeroing hist.

    .text
    .globl histogram
    .type  histogram, @function
histogram:
    push   %rbx
    push   %r12
    push   %r13

    mov    %rcx, %r12              # r12 = hist base (persistent)
    mov    %rsi, %rbx              # rbx = data pointer (walking)
    lea    (%rsi,%rdi,8), %r13     # r13 = one-past-the-end of data

    # ---------------- Phase A: zero hist ----------------
    vpxor  %xmm0, %xmm0, %xmm0     # ymm0 = 0 (VEX.128 zeroes upper bits)

    # r9 = hist + 8*(nbins & -4): end of the 4-long vector-zeroed region
    mov    %rdx, %r9
    and    $-4, %r9
    lea    (%r12,%r9,8), %r9

    mov    %rdx, %r10              # r10 = scratch pointer, starts at hist base
    cmp    %r9, %r10
    jae    .Lzero_tail
.Lzero_vec:
    vmovups %ymm0, (%r10)          # hist is only 8-byte aligned -> unaligned store
    add    $32, %r10
    cmp    %r9, %r10
    jb     .Lzero_vec

.Lzero_tail:
    # zero the remaining nbins & 3 longs, continuing at r9
    mov    %rdx, %r8
    and    $3, %r8
    jz     .Lcount
    mov    %r9, %r10               # tail starts where the vector part ended
.Lzero_tail_loop:
    movq   $0, (%r10)
    add    $8, %r10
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
