/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 *  for i in [0,n):
 *      tmp[i] = 0; y[i] = 0;
 *      for j in [0,n):
 *          tmp[i] += A[i*n+j]*x[j];
 *          y[i]   += B[i*n+j]*x[j];
 *      y[i] = alpha*tmp[i] + beta*y[i];
 *
 * A, B are n x n row-major.  AVX2 (no AVX-512, no FMA needed).
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        /* System V AMD64:
             rdi = n
             xmm0 = alpha, xmm1 = beta
             rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
           No caller-saved register is preserved (they need not be) and no
           callee-saved register is touched, so this is a pure leaf function
           with no stack frame. */
        vmovapd %xmm0, %xmm14            /* alpha                                  */
        vmovapd %xmm1, %xmm15            /* beta                                   */

        xorq    %r10, %r10               /* i = 0                                  */

        .p2align 4
.Lrow:
        /* ---------------- accumulators for row i ---------------- */
        vxorpd  %ymm0,   %ymm0,   %ymm0  /* accA[0..3]                             */
        vxorpd  %ymm10,  %ymm10,  %ymm10 /* accA[4..7]                             */
        vxorpd  %ymm1,   %ymm1,   %ymm1  /* accB[0..3]                             */
        vxorpd  %ymm11,  %ymm11,  %ymm11 /* accB[4..7]                             */
        vxorpd  %xmm12,  %xmm12,  %xmm12 /* scalar tail acc for A                  */
        vxorpd  %xmm13,  %xmm13,  %xmm13 /* scalar tail acc for B                  */

        xorq    %rax, %rax               /* j = 0                                  */

        /* ---------------- 8 elements per iteration ---------------- */
        movq    %rdi, %r11
        shrq    $3, %r11                 /* n / 8                                  */
        testq   %r11, %r11
        jz      .Lvec4

        .p2align 4
.Lloop8:
        vmovupd (%rsi,%rax,8),    %ymm4  /* A[i,j]   .. A[i,j+3]                   */
        vmovupd 32(%rsi,%rax,8),  %ymm6  /* A[i,j+4] .. A[i,j+7]                   */
        vmovupd (%rdx,%rax,8),    %ymm5  /* B[i,j]   .. B[i,j+3]                   */
        vmovupd 32(%rdx,%rax,8),  %ymm7  /* B[i,j+4] .. B[i,j+7]                   */
        vmovupd (%r8,%rax,8),     %ymm2  /* x[j]     .. x[j+3]                     */
        vmovupd 32(%r8,%rax,8),   %ymm3  /* x[j+4]   .. x[j+7]                     */

        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm10, %ymm10
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  %ymm3, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm11, %ymm11

        addq    $8, %rax
        decq    %r11
        jnz     .Lloop8

        /* ---------------- one 4-wide group if needed ---------------- */
.Lvec4:
        movq    %rdi, %r11
        andq    $4, %r11
        jz      .Ltail
        vmovupd (%rsi,%rax,8),   %ymm4
        vmovupd (%rdx,%rax,8),   %ymm5
        vmovupd (%r8,%rax,8),    %ymm2
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $4, %rax

        /* ---------------- scalar tail (0..3 elements) ---------------- */
.Ltail:
        cmpq    %rdi, %rax
        jae     .Lsum

        .p2align 4
.Lloop1:
        vmovsd  (%r8,%rax,8),    %xmm4   /* x[j]                                    */
        vmovsd  (%rsi,%rax,8),   %xmm5   /* A[i,j]                                  */
        vmovsd  (%rdx,%rax,8),   %xmm6   /* B[i,j]                                  */
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm12, %xmm12
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm13, %xmm13
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lloop1

        /* ---------------- reduction and store ---------------- */
.Lsum:
        vaddpd  %ymm10, %ymm0, %ymm0
        vaddpd  %ymm11, %ymm1, %ymm1

        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm12, %xmm0, %xmm12   /* sumA = tmp[i]                           */

        vextractf128 $1, %ymm1, %xmm5
        vaddpd  %xmm5, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1
        vaddsd  %xmm13, %xmm1, %xmm13   /* sumB = B row dot x                       */

        vmovsd  %xmm12, (%rcx)          /* tmp[i] = sumA                            */
        vmulsd  %xmm14, %xmm12, %xmm12  /* alpha * tmp[i]                           */
        vmulsd  %xmm15, %xmm13, %xmm13  /* beta  * sumB                             */
        vaddsd  %xmm13, %xmm12, %xmm12
        vmovsd  %xmm12, (%r9)           /* y[i]                                     */

        /* ---------------- next row ---------------- */
        leaq    (%rsi,%rdi,8), %rsi     /* A += n                                   */
        leaq    (%rdx,%rdi,8), %rdx     /* B += n                                   */
        addq    $8, %rcx                /* tmp++                                    */
        addq    $8, %r9                 /* y++                                      */
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lrow

        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section        .note.GNU-stack,"",@progbits
