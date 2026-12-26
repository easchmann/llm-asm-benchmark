/* ------------------------------------------------------------------
 *  void bicg(long m, long n, const double *A, double *s,
 *            double *q, const double *p, const double *r);
 * ------------------------------------------------------------------
 *  Layout
 *      A   : n x m row-major matrix,  A[i][j] == A[i*m + j]
 *      s,p : vectors of length m
 *      q,r : vectors of length n
 *
 *  Semantics
 *      for (j = 0; j < m; j++) s[j] = 0.0;
 *      for (i = 0; i < n; i++) {
 *          double acc = 0.0;
 *          for (j = 0; j < m; j++) acc += A[i][j] * p[j];
 *          q[i] = acc;
 *          for (j = 0; j < m; j++) s[j] += r[i] * A[i][j];
 *      }
 *
 *  The two inner loops are fused into a single streaming pass over the
 *  row of A, so every element of A is read only once from memory.
 *
 *  Register map
 *      r15 = m              rbx  = rows left
 *      rdx = A (row i)      rcx  = s        r9 = p
 *      r12 = &q[i]          r13  = &r[i]
 *      ymm7 = [r[i] r[i] r[i] r[i]]
 *      ymm2..ymm5 = partial dot-product accumulators (4 lanes each)
 *      xmm6 = scalar remainder of the dot product
 * ------------------------------------------------------------------ */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r15

        movq    %rdi, %r15              /* m                          */
        movq    %rsi, %rbx              /* rows left                  */
        movq    %r8,  %r12              /* q                          */
        movq    16(%rbp), %r13          /* r (7th argument)           */

        /* ----------------------------------------------------------
         *  s[0 .. m-1] = 0
         * ---------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rcx, %rdi              /* write cursor               */
        movq    %r15, %rax              /* elements left              */
.Lzero_vec:
        cmpq    $4, %rax
        jb      .Lzero_vec_done
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rax
        jmp     .Lzero_vec
.Lzero_vec_done:
        testq   %rax, %rax
        jz      .Lzero_done
.Lzero_sca:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lzero_sca
.Lzero_done:

        /* ----------------------------------------------------------
         *  row loop
         * ---------------------------------------------------------- */
        testq   %rbx, %rbx
        jz      .Ldone

.Lrow:
        vbroadcastsd (%r13), %ymm7      /* ymm7 = r[i] broadcast      */

        movq    %rdx, %rdi              /* A cursor                   */
        movq    %r9,  %rsi              /* p cursor                   */
        movq    %rcx, %r10              /* s cursor                   */
        movq    %r15, %r11              /* columns left               */

        vxorpd  %ymm2, %ymm2, %ymm2     /* dot product accumulators   */
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %xmm6, %xmm6, %xmm6     /* scalar remainder           */

        /* ----- 16 columns per iteration ----- */
.Lbig:
        cmpq    $16, %r11
        jb      .Lmid

        /* j+0 .. j+3 */
        vmovupd (%rdi), %ymm0
        vmulpd  (%rsi), %ymm0, %ymm1    /* A * p                      */
        vaddpd  %ymm1, %ymm2, %ymm2     /* acc0 += ...                */
        vmulpd  %ymm7, %ymm0, %ymm0     /* r[i] * A                   */
        vaddpd  (%r10), %ymm0, %ymm0
        vmovupd %ymm0, (%r10)           /* s += ...                   */

        /* j+4 .. j+7 */
        vmovupd 32(%rdi), %ymm0
        vmulpd  32(%rsi), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        vmulpd  %ymm7, %ymm0, %ymm0
        vaddpd  32(%r10), %ymm0, %ymm0
        vmovupd %ymm0, 32(%r10)

        /* j+8 .. j+11 */
        vmovupd 64(%rdi), %ymm0
        vmulpd  64(%rsi), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4
        vmulpd  %ymm7, %ymm0, %ymm0
        vaddpd  64(%r10), %ymm0, %ymm0
        vmovupd %ymm0, 64(%r10)

        /* j+12 .. j+15 */
        vmovupd 96(%rdi), %ymm0
        vmulpd  96(%rsi), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm5, %ymm5
        vmulpd  %ymm7, %ymm0, %ymm0
        vaddpd  96(%r10), %ymm0, %ymm0
        vmovupd %ymm0, 96(%r10)

        addq    $128, %rdi
        addq    $128, %rsi
        addq    $128, %r10
        subq    $16, %r11
        jmp     .Lbig

        /* ----- 4 columns per iteration ----- */
.Lmid:
        cmpq    $4, %r11
        jb      .Lsca
        vmovupd (%rdi), %ymm0
        vmulpd  (%rsi), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm7, %ymm0, %ymm0
        vaddpd  (%r10), %ymm0, %ymm0
        vmovupd %ymm0, (%r10)
        addq    $32, %rdi
        addq    $32, %rsi
        addq    $32, %r10
        subq    $4, %r11
        jmp     .Lmid

        /* ----- remaining 1 .. 3 columns ----- */
.Lsca:
        testq   %r11, %r11
        jz      .Lreduce
.Lsca_loop:
        vmovsd  (%rdi), %xmm0           /* x = A[i][j]                */
        vmulsd  (%rsi), %xmm0, %xmm1    /* x * p[j]                   */
        vaddsd  %xmm1, %xmm6, %xmm6     /* scalar partial sum         */
        vmulsd  %xmm7, %xmm0, %xmm0     /* r[i] * x                   */
        vaddsd  (%r10), %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)           /* s[j] += ...                */
        addq    $8, %rdi
        addq    $8, %rsi
        addq    $8, %r10
        decq    %r11
        jnz     .Lsca_loop

        /* ----- horizontal reduction -> q[i] ----- */
.Lreduce:
        vextractf128 $1, %ymm2, %xmm0
        vextractf128 $1, %ymm3, %xmm1
        vextractf128 $1, %ymm4, %xmm3
        vextractf128 $1, %ymm5, %xmm5

        vaddpd  %xmm0, %ymm2, %ymm2     /* fold ymm2, ymm3            */
        vaddpd  %xmm1, %ymm3, %ymm3
        vaddpd  %xmm3, %ymm2, %xmm2     /* xmm2 = 2 partial sums      */
        vaddpd  %xmm3, %xmm4, %xmm3     /* xmm3 = fold of ymm4        */
        vaddpd  %xmm5, %ymm5, %ymm5     /* xmm5 = fold of ymm5        */
        vaddpd  %xmm5, %xmm3, %xmm3     /* xmm3 = 2 partial sums      */
        vaddpd  %xmm3, %xmm2, %xmm2     /* xmm2 = 2 partial sums      */

        vaddsd  %xmm6, %xmm2, %xmm2     /* scalar remainder -> lane0  */
        vpermilpd $1, %xmm2, %xmm0      /* swap the two lanes         */
        vaddsd  %xmm0, %xmm2, %xmm2     /* lane0 = total sum          */
        vmovsd  %xmm2, (%r12)           /* q[i] = ...                 */

        /* ----- next row ----- */
        addq    $8, %r12                /* &q[i+1]                    */
        addq    $8, %r13                /* &r[i+1]                    */
        leaq    (%rdx,%r15,8), %rdx     /* A += m (next row)          */
        decq    %rbx
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
