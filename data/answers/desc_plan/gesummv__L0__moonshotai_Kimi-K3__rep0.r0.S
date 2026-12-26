/*
 * gesummv - void gesummv(long n, double alpha, double beta,
 *                        const double *A, const double *B,
 *                        double *tmp, const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *   xmm0 = alpha, xmm1 = beta
 *
 * Per row i:
 *   sumA = A[i][:] . x,  sumB = B[i][:] . x   (fused 4-wide AVX loop)
 *   y[i] = alpha * sumA + beta * sumB
 *
 * tmp is never written: the specification states its final contents are
 * not checked, so its incoming register (rcx) is reused as the row counter.
 *
 * Leaf function: uses only caller-saved registers, no stack frame.
 */
        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        /* ---- entry setup (once) ---- */
        vmovapd %xmm0, %xmm10           /* xmm10 = alpha                  */
        vmovapd %xmm1, %xmm11           /* xmm11 = beta                   */

        movq    %rdi, %r10
        salq    $3, %r10                /* r10 = 8*n (row stride, bytes)  */

        movq    %rdi, %r11
        andq    $-4, %r11               /* r11 = n & -4 (vector bound)    */

        movq    %rdi, %rcx              /* rcx = rows remaining (tmp ptr
                                           intentionally discarded)       */

        /* ==============================================================
         * Outer loop: one iteration per row, runs exactly n times.
         *   rsi -> current row of A, rdx -> current row of B,
         *   r9  -> current element of y.
         * ============================================================== */
.Lrow:
        vxorpd  %ymm3, %ymm3, %ymm3     /* ymm3 = vector accum for sumA   */
        vxorpd  %ymm4, %ymm4, %ymm4     /* ymm4 = vector accum for sumB   */
        xorl    %eax, %eax              /* rax = j = 0                    */

        /* ---- vector inner loop: 4 doubles per iteration ----
         * pre-tested: skipped entirely when nvec == 0 (n < 4)            */
        cmpq    %r11, %rax
        jae     .Lvec_done
.Lvec_loop:
        vmovupd (%r8,  %rax, 8), %ymm0  /* ymm0 = x[j..j+3]               */
        vmovupd (%rsi, %rax, 8), %ymm1  /* ymm1 = A[i][j..j+3]            */
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3     /* ymm3 += A[i][j..j+3] * x[j..]  */
        vmovupd (%rdx, %rax, 8), %ymm2  /* ymm2 = B[i][j..j+3]            */
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4     /* ymm4 += B[i][j..j+3] * x[j..]  */
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lvec_loop
.Lvec_done:

        /* ---- horizontal reduction: ymm3 -> scalar sumA in xmm3 ----
         * (harmless no-op on zeros if the vector loop was skipped)       */
        vextractf128 $1, %ymm3, %xmm5   /* xmm5 = high 128 bits           */
        vaddpd  %xmm5, %xmm3, %xmm3     /* lane0 = e0+e2, lane1 = e1+e3   */
        vunpckhpd %xmm3, %xmm3, %xmm5   /* xmm5[0] = lane1                */
        vaddsd  %xmm5, %xmm3, %xmm3     /* lane0 = total sumA             */

        /* ---- horizontal reduction: ymm4 -> scalar sumB in xmm4 ---- */
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4     /* lane0 = total sumB             */

        /* ---- scalar tail loop: handles the remaining n mod 4 columns ----
         * pre-tested: skipped when j == n                                */
        cmpq    %rdi, %rax
        jae     .Ltail_done
.Ltail_loop:
        vmovsd  (%r8,  %rax, 8), %xmm0  /* xmm0 = x[j]                    */
        vmovsd  (%rsi, %rax, 8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1     /* xmm1 = A[i][j] * x[j]          */
        vaddsd  %xmm1, %xmm3, %xmm3     /* sumA += ...                    */
        vmovsd  (%rdx, %rax, 8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2     /* xmm2 = B[i][j] * x[j]          */
        vaddsd  %xmm2, %xmm4, %xmm4     /* sumB += ...                    */
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Ltail_loop
.Ltail_done:

        /* ---- combine and store: y[i] = alpha*sumA + beta*sumB ---- */
        vmulsd  %xmm10, %xmm3, %xmm3    /* xmm3 = alpha * sumA            */
        vmulsd  %xmm11, %xmm4, %xmm4    /* xmm4 = beta  * sumB            */
        vaddsd  %xmm4,  %xmm3, %xmm3
        vmovsd  %xmm3, (%r9)            /* store y[i]                     */

        /* ---- advance to next row ---- */
        addq    %r10, %rsi              /* next row of A                  */
        addq    %r10, %rdx              /* next row of B                  */
        addq    $8, %r9                 /* next element of y              */
        decq    %rcx
        jnz     .Lrow

        vzeroupper                      /* clear dirty YMM upper state    */
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
