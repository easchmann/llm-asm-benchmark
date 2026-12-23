/* void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * tmp = A * x ;  y = A^T * tmp
 *
 * Arguments (System V ABI):
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Register usage:
 *   rdx = pointer to current row of A (advances by 8*n per row)
 *   r9  = pointer to tmp[i]           (advances by 8 per row)
 *   rdi = remaining row counter
 *   rsi = n
 *   r10 = column index j
 *   r11 = n & -4   (end of the 4-wide vector part)
 *   ymm0 = zero vector (for clearing y)
 *   ymm1 = dot-product accumulator
 *   ymm2 = dot-product scratch
 *   ymm3 = broadcast of s = tmp[i]
 *   ymm4 = y-update scratch
 *
 * Only caller-saved registers are used; the stack is untouched.
 * All vector loads/stores are unaligned (arrays are only 8-byte aligned).
 */

    .text
    .globl  atax
    .type   atax, @function

atax:
    /* r11 = n rounded down to a multiple of 4 */
    movq    %rsi, %r11
    andq    $-4, %r11

    /* ---- clear y[0..n-1] (initial contents are undefined) ---- */
    xorq    %r10, %r10                  /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
.Lclr_vec:
    cmpq    %r11, %r10
    jge     .Lclr_scalar
    vmovupd %ymm0, (%r8,%r10,8)         /* y[j..j+3] = 0 */
    addq    $4, %r10
    jmp     .Lclr_vec
.Lclr_scalar:
    cmpq    %rsi, %r10
    jge     .Lrow_loop
    vmovsd  %xmm0, (%r8,%r10,8)         /* y[j] = 0 */
    addq    $1, %r10
    jmp     .Lclr_scalar

    /* ---- outer loop over rows i = 0..m-1 ---- */
.Lrow_loop:
    /* (a) dot product: s = sum_j A[i][j] * x[j] */
    xorq    %r10, %r10                  /* j = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1         /* 4 lane accumulators */
.Ldot_vec:
    cmpq    %r11, %r10
    jge     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm2        /* A[i][j..j+3] */
    vmulpd  (%rcx,%r10,8), %ymm2, %ymm2 /* * x[j..j+3] */
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_reduce:
    /* fold the four lanes of ymm1 into one scalar in xmm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1         /* lane0+lane2, lane1+lane3 */
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1         /* s (scalar, low double) */
.Ldot_scalar:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm2        /* A[i][j] */
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2 /* * x[j] */
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $1, %r10
    jmp     .Ldot_scalar
.Ldot_done:
    /* (b) tmp[i] = s */
    vmovsd  %xmm1, (%r9)

    /* (c) y[j] += A[i][j] * s for all j */
    vbroadcastsd (%r9), %ymm3           /* s in all four lanes */
    xorq    %r10, %r10                  /* j = 0 */
.Lupd_vec:
    cmpq    %r11, %r10
    jge     .Lupd_scalar
    vmovupd (%rdx,%r10,8), %ymm4        /* A[i][j..j+3] */
    vmulpd  %ymm3, %ymm4, %ymm4         /* * s */
    vaddpd  (%r8,%r10,8), %ymm4, %ymm4  /* + y[j..j+3] */
    vmovupd %ymm4, (%r8,%r10,8)         /* store y[j..j+3] */
    addq    $4, %r10
    jmp     .Lupd_vec
.Lupd_scalar:
    cmpq    %rsi, %r10
    jge     .Lrow_next
    vmovsd  (%rdx,%r10,8), %xmm4        /* A[i][j] */
    vmulsd  %xmm3, %xmm4, %xmm4         /* * s */
    vaddsd  (%r8,%r10,8), %xmm4, %xmm4  /* + y[j] */
    vmovsd  %xmm4, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Lupd_scalar

    /* (d) advance to the next row */
.Lrow_next:
    leaq    (%rdx,%rsi,8), %rdx         /* rdx += 8*n */
    addq    $8, %r9                     /* r9 points at tmp[i+1] */
    subq    $1, %rdi
    jg      .Lrow_loop

    vzeroupper
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
