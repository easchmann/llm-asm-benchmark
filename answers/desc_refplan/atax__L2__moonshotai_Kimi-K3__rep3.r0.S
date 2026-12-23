/* atax: y = A^T (A x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9
 *
 * Register use inside:
 *   rdi = rows remaining (counted down from m to 0)
 *   rsi = n
 *   rdx = pointer to current row of A (advances by 8*n per row)
 *   rcx = x
 *   r8  = y
 *   r9  = pointer to tmp[i] (advances by 8 per row)
 *   r10 = column index j
 *   r11 = n & -4  (end of 4-wide vector part)
 *
 * Only caller-saved registers are used; the stack is never touched.
 * All vector memory accesses are unaligned (arrays only guaranteed
 * 8-byte alignment).  AVX (VEX) encodings only, no FMA, no AVX-512.
 */
    .text
    .globl  atax
    .type   atax, @function
atax:
    /* r11 = n rounded down to a multiple of 4 */
    movq    %rsi, %r11
    andq    $-4, %r11

    /* ---- clear y (initial contents undefined) ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10              /* j = 0 */
.Lclr_vec:
    cmpq    %r11, %r10
    jge     .Lclr_tail
    vmovupd %ymm0, (%r8,%r10,8)     /* y[j..j+3] = 0 */
    addq    $4, %r10
    jmp     .Lclr_vec
.Lclr_tail:
    cmpq    %rsi, %r10
    jge     .Lrow_loop
    vmovsd  %xmm0, (%r8,%r10,8)     /* y[j] = 0 */
    addq    $1, %r10
    jmp     .Lclr_tail

    /* ---- main loop over rows (rdi = m .. 1) ---- */
.Lrow_loop:
    /* s = dot(A[i][:], x) */
    xorq    %r10, %r10              /* j = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1     /* 4 partial sums */
.Ldot_vec:
    cmpq    %r11, %r10
    jge     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm2    /* A[i][j..j+3] */
    vmulpd  (%rcx,%r10,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_reduce:
    /* fold 4 lanes into one scalar: (hi128+lo128), then (hi64+lo64) */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
.Ldot_tail:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm2    /* A[i][j] */
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $1, %r10
    jmp     .Ldot_tail
.Ldot_done:
    vmovsd  %xmm1, (%r9)            /* tmp[i] = s */

    /* y[j] += A[i][j] * s for all j */
    vbroadcastsd (%r9), %ymm3       /* splat s to 4 lanes */
    xorq    %r10, %r10              /* j = 0 */
.Lupd_vec:
    cmpq    %r11, %r10
    jge     .Lupd_tail
    vmovupd (%rdx,%r10,8), %ymm4    /* A[i][j..j+3] */
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r8,%r10,8), %ymm5     /* y[j..j+3] */
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupd_vec
.Lupd_tail:
    cmpq    %rsi, %r10
    jge     .Lrow_next
    vmovsd  (%rdx,%r10,8), %xmm4    /* A[i][j] */
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r8,%r10,8), %xmm5     /* y[j] */
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lupd_tail
.Lrow_next:
    leaq    (%rdx,%rsi,8), %rdx     /* next row of A */
    addq    $8, %r9                 /* &tmp[i] -> &tmp[i+1] */
    decq    %rdi
    jg      .Lrow_loop

    vzeroupper
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
