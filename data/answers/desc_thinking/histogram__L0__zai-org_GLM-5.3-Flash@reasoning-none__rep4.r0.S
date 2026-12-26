/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI registers on entry:
 *   rdi = n      rsi = data      rdx = nbins      rcx = hist
 *
 * Pass 1: zero hist[0 .. nbins-1]  (AVX 32-byte stores + scalar tail)
 * Pass 2: for i in 0..n-1: hist[data[i]]++;
 *
 * data[i] is guaranteed to be in [0, nbins-1], so no bounds check is
 * needed.  Only caller-saved registers are used, no calls are made.
 */

    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:
    /* Keep what is still needed after the zeroing pass. */
    movq    %rdi, %r9                 /* r9 = n                       */
    movq    %rcx, %r8                 /* r8 = hist base               */

    /* ---------------- pass 1: clear the histogram ---------------- */
    vpxor   %xmm0, %xmm0, %xmm0       /* ymm0 = all zeros             */
    movq    %r8,  %rdi                /* rdi = running write pointer  */
    movq    %rdx, %rax                /* rax = bins left to clear     */

.Lzero32:
    cmpq    $4, %rax                  /* at least 4 longs (32B) left? */
    jb      .Lzero_tail
    vmovdqu %ymm0, (%rdi)             /* clear 4 longs at once        */
    addq    $32, %rdi
    subq    $4, %rax
    jne     .Lzero32                  /* exactly 0 -> fall through    */
    jmp     .Lzero_done

.Lzero_tail:
    testq   %rax, %rax
    je      .Lzero_done
.Lzero8:
    movq    $0, (%rdi)                /* clear remaining 1..3 longs   */
    addq    $8, %rdi
    subq    $1, %rax
    jne     .Lzero8

.Lzero_done:
    vzeroupper                        /* leave no dirty YMM state     */

    /* ---------------- pass 2: count the values ---------------- */
    movq    %r9, %rcx                 /* rcx = n                      */
    testq   %rcx, %rcx
    je      .Ldone
    .p2align 4
.Linc:
    movq    (%rsi), %rax              /* rax = data[i]                */
    addq    $8, %rsi
    incq    (%r8,%rax,8)              /* hist[data[i]] += 1           */
    decq    %rcx
    jne     .Linc
.Ldone:
    ret

    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
