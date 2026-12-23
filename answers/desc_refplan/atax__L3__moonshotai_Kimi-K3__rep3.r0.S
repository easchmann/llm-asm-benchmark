    .text
    .globl  atax
    .type   atax, @function

/* void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * Arguments (System V):
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Register use inside:
 *   rdx = pointer to current row of A (advances by 8*n per row)
 *   rdi = remaining row count
 *   r9  = pointer to tmp[i] (advances by 8 per row)
 *   r10 = column index j
 *   r11 = n & -4 (end of 4-wide vector part)
 *   ymm0 = accumulator (dot) / broadcast s (update)
 *   ymm1 = scratch
 */
atax:
    movq    %rsi, %r11
    andq    $-4, %r11              /* r11 = n rounded down to multiple of 4 */

    /* ---- clear y: y[j] = 0 for j in [0, n) (initial contents undefined) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d           /* j = 0 */
.Lclear_vec:
    cmpq    %r11, %r10
    jae     .Lclear_scalar
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vec
.Lclear_scalar:
    cmpq    %rsi, %r10
    jae     .Lrows
    vmovsd  %xmm0, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lclear_scalar

    /* ---- row loop: rdi rows remain, rdx = &A[i][0], r9 = &tmp[i] */
.Lrows:
    /* dot product s = sum_j A[i][j] * x[j] */
    vxorpd  %ymm0, %ymm0, %ymm0    /* four lane accumulators */
    xorl    %r10d, %r10d           /* j = 0 */
.Ldot_vec:
    cmpq    %r11, %r10
    jae     .Ldot_hsum
    vmovupd (%rdx,%r10,8), %ymm1   /* A[i][j..j+3] */
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm1   /* * x[j..j+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_hsum:
    /* fold 4 lanes of ymm0 into scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    /* low+high 128-bit halves */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    /* low two doubles */
.Ldot_scalar:
    cmpq    %rsi, %r10
    jae     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r10
    jmp     .Ldot_scalar
.Ldot_done:
    vmovsd  %xmm0, (%r9)           /* tmp[i] = s */

    /* y[j] += A[i][j] * s for all j */
    vbroadcastsd (%r9), %ymm0      /* s in all four lanes (also low lane of xmm0) */
    xorl    %r10d, %r10d           /* j = 0 */
.Lupd_vec:
    cmpq    %r11, %r10
    jae     .Lupd_scalar
    vmovupd (%rdx,%r10,8), %ymm1   /* A[i][j..j+3] */
    vmulpd  %ymm0, %ymm1, %ymm1    /* * s */
    vaddpd  (%r8,%r10,8), %ymm1, %ymm1    /* + y[j..j+3] */
    vmovupd %ymm1, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupd_vec
.Lupd_scalar:
    cmpq    %rsi, %r10
    jae     .Lrow_next
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lupd_scalar
.Lrow_next:
    leaq    (%rdx,%rsi,8), %rdx    /* next row of A */
    addq    $8, %r9                /* next tmp element */
    decq    %rdi
    jne     .Lrows

    vzeroupper
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
