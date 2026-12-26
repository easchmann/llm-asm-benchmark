/*
 * atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * System V AMD64:  rdi = m   rsi = n   rdx = A   rcx = x   r8 = y   r9 = tmp
 *
 * A is the m x n row-major matrix, x and y have n doubles, tmp has m doubles.
 * y is write-only (its initial contents are undefined), tmp is scratch space.
 *
 * Register plan:
 *   rdi  - remaining number of rows
 *   rsi  - n (constant)
 *   rdx  - pointer to current row of A (advances by 8*n per row)
 *   rcx  - x  (constant base)
 *   r8   - y  (constant base)
 *   r9   - pointer to current tmp[i] (advances by 8 per row)
 *   r11  - n & ~3   (end of the 4-wide vector part of the column loop)
 *   r10  - column index j
 *   ymm0 - zero
 *   ymm1 - 4-lane dot-product accumulator
 *   ymm5 - broadcast of tmp[i] (scalar s in all four lanes)
 *
 * Only caller-saved registers are used; the stack is never touched.
 *
 * IMPORTANT: memory is accessed only with vmovupd / vmovsd (unaligned-safe).
 * All packed/scalar arithmetic uses register operands exclusively, because a
 * VEX-encoded packed instruction with a vector memory operand needs that
 * memory operand naturally aligned, and the arrays are only 8-byte aligned.
 * No FMA, no AVX-512.
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        movq    %rsi, %r11
        andq    $-4, %r11                /* r11 = n & ~3 (vector limit)   */

        vxorpd  %ymm0, %ymm0, %ymm0      /* ymm0 = 0.0                    */

        /* ------------- y[j] = 0.0 for all j ------------- */
        xorq    %r10, %r10
        cmpq    %r11, %r10
        jae     .Lclr_scalar
.Lclr_vec:
        vmovupd %ymm0, (%r8,%r10,8)      /* y[j..j+3] = 0  (unaligned)    */
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Lclr_vec
.Lclr_scalar:
        cmpq    %rsi, %r10
        jae     .Lclr_done
.Lclr_s:
        vmovsd  %xmm0, (%r8,%r10,8)      /* y[j] = 0                      */
        incq    %r10
        cmpq    %rsi, %r10
        jb      .Lclr_s
.Lclr_done:

        testq   %rdi, %rdi
        jle     .Lepilog

        /* ------------- row loop ------------- */
.Lrow:

        /* ---- tmp[i] = sum_j A[i][j] * x[j] ---- */
        vxorpd  %ymm1, %ymm1, %ymm1      /* 4-lane accumulator            */
        xorq    %r10, %r10
        cmpq    %r11, %r10
        jae     .Ldot_reduce
.Ldot_vec:
        vmovupd (%rdx,%r10,8), %ymm2     /* A[i][j..j+3]   (unaligned)    */
        vmovupd (%rcx,%r10,8), %ymm3     /* x[j..j+3]      (unaligned)    */
        vmulpd  %ymm3, %ymm2, %ymm2      /* register form only            */
        vaddpd  %ymm2, %ymm1, %ymm1      /* register form only            */
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Ldot_vec
.Ldot_reduce:
        /* horizontal sum of the four lanes into xmm1[0] */
        vextractf128 $1, %ymm1, %xmm2    /* upper 128 bits                */
        vaddpd  %xmm2, %xmm1, %xmm1      /* [a0+a2, a1+a3]                */
        vunpckhpd %xmm1, %xmm1, %xmm2    /* xmm2[0] = xmm1[1]             */
        vaddsd  %xmm2, %xmm1, %xmm1      /* s in xmm1[0]                  */

        cmpq    %rsi, %r10
        jae     .Ldot_done
.Ldot_s:                                 /* scalar tail: j = n%4 columns  */
        vmovsd  (%rdx,%r10,8), %xmm2     /* A[i][j]                       */
        vmovsd  (%rcx,%r10,8), %xmm3     /* x[j]                          */
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        incq    %r10
        cmpq    %rsi, %r10
        jb      .Ldot_s
.Ldot_done:
        vmovsd  %xmm1, (%r9)             /* tmp[i] = s                    */

        /* ---- y[j] += A[i][j] * tmp[i] ---- */
        vmovsd  (%r9), %xmm5             /* load s scalar-wise            */
        vmovddup %xmm5, %xmm5            /* [s, s]                        */
        vinsertf128 $1, %xmm5, %ymm5, %ymm5  /* ymm5 = [s, s, s, s]       */

        xorq    %r10, %r10
        cmpq    %r11, %r10
        jae     .Ly_scalar
.Ly_vec:
        vmovupd (%rdx,%r10,8), %ymm2     /* A[i][j..j+3]                  */
        vmulpd  %ymm5, %ymm2, %ymm2      /* A * s (register form)         */
        vmovupd (%r8,%r10,8), %ymm3      /* y[j..j+3]                     */
        vaddpd  %ymm3, %ymm2, %ymm2      /* y + A*s (register form)       */
        vmovupd %ymm2, (%r8,%r10,8)      /* store back (unaligned)        */
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Ly_vec
.Ly_scalar:
        cmpq    %rsi, %r10
        jae     .Lrow_next
.Ly_s:
        vmovsd  (%rdx,%r10,8), %xmm2     /* A[i][j]                       */
        vmulsd  %xmm5, %xmm2, %xmm2      /* A[i][j] * s                   */
        vmovsd  (%r8,%r10,8), %xmm3      /* y[j]                          */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%r10,8)      /* y[j] = ...                    */
        incq    %r10
        cmpq    %rsi, %r10
        jb      .Ly_s

.Lrow_next:
        leaq    (%rdx,%rsi,8), %rdx      /* advance to next row of A      */
        addq    $8, %r9                  /* next tmp element              */
        decq    %rdi
        jg      .Lrow

.Lepilog:
        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
