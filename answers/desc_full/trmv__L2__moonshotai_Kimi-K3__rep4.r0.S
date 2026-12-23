    .text
    .globl  trmv
    .type   trmv, @function

/* void trmv(long n, const double *L, const double *x, double *y)
 *
 *   rdi = n
 *   rsi = L  (row-major n x n, only lower triangle j <= i is valid)
 *   rdx = x
 *   rcx = y
 *
 * Computes y = L*x, i.e. y[i] = sum_{j=0}^{i} L[i*n+j] * x[j].
 */
trmv:
    xorl    %r8d, %r8d              /* i = 0 */

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    leaq    1(%r8), %r9             /* row length = i+1 */
    vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator = 0 */
    xorl    %r10d, %r10d            /* j = 0 */

    /* 4-wide main loop: while (j+4 <= len) */
.Lvec_loop:
    leaq    4(%r10), %rax
    cmpq    %r9, %rax
    jg      .Lvec_done
    vmovupd (%rsi,%r10,8), %ymm1
    vmulpd  (%rdx,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Lvec_loop
.Lvec_done:

    /* horizontal sum of ymm0 into low double of xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar tail: remaining 0..3 elements (also handles len < 4) */
.Lscalar_loop:
    cmpq    %r9, %r10
    jge     .Lscalar_done
    vmovsd  (%rsi,%r10,8), %xmm1
    vmulsd  (%rdx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Lscalar_loop
.Lscalar_done:

    vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i] = result */
    leaq    (%rsi,%rdi,8), %rsi     /* advance L to next row: L += n */
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
