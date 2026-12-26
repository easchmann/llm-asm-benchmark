# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Strategy: zero the hist array (SIMD bulk + scalar tail), then count
# occurrences by loading each data element and incrementing the
# corresponding hist slot. The counting loop must be scalar since
# scattered increments require AVX-512 (not allowed).

    .text
    .globl histogram
    .type histogram, @function

histogram:
    /* ---- Zero hist (nbins * 8 bytes) ---- */

    movq    %rcx, %r9               /* r9 = current zeroing pointer */
    movq    %rdx, %r8
    shrq    $2, %r8                 /* number of 32-byte (4-long) chunks */
    vpxor   %xmm0, %xmm0, %xmm0     /* zero vector */

.Lzero_vec:
    testq   %r8, %r8
    jz      .Lzero_tailprep
    vmovdqu %ymm0, (%r9)
    addq    $32, %r9
    decq    %r8
    jmp     .Lzero_vec

.Lzero_tailprep:
    movq    %rdx, %r8               /* remaining nbins & 3 elements */
    andq    $3, %r8
    jz      .Lcount_init

.Lzero_tail:
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %r8
    jnz     .Lzero_tail

.Lcount_init:
    leaq    (%rsi,%rdi,8), %r10     /* r10 = one-past-end of data */

    /* ---- Counting loop ---- */

.Lcount_loop:
    cmpq    %r10, %rsi
    jae     .Ldone
    movq    (%rsi), %rax            /* value v, guaranteed 0 <= v < nbins */
    incq    (%rcx,%rax,8)           /* hist[v] += 1 */
    addq    $8, %rsi
    jmp     .Lcount_loop

.Ldone:
    vzeroupper
    ret

    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
