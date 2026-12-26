/*
 *  void gesummv(long n, double alpha, double beta,
 *               const double *A, const double *B, double *tmp,
 *               const double *x, double *y);
 *
 *  System V AMD64 ABI:
 *      rdi = n , xmm0 = alpha , xmm1 = beta
 *      rsi = A , rdx = B , rcx = tmp , r8 = x , r9 = y
 *
 *  A and B are n x n, row-major.  For every row i:
 *
 *      y[i] = alpha * sum_j A[i][j]*x[j]  +  beta * sum_j B[i][j]*x[j]
 *
 *  tmp is not needed, so it is simply ignored (its final contents are
 *  not checked by the caller).
 *
 *  Only VEX-encoded AVX (SSE2-compatible semantics) is used, no FMA and
 *  no AVX-512.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 5

gesummv:
        test    %rdi, %rdi
        jle     .Ldone                      /* nothing to do if n <= 0 */

        lea     (%r9,%rdi,8), %rcx          /* rcx = end pointer of y      */
        mov     %rdi, %r11
        shl     $3, %r11                    /* r11 = 8*n = row stride A,B  */
        mov     %rdi, %rax
        and     $-16, %rax                  /* rax = n & ~15 (SIMD part)   */

        /* --------------------------------------------------------------
         *  per row
         * -------------------------------------------------------------- */
.Lrow:
        xor     %r10, %r10                  /* j = 0                       */

        vxorpd  %ymm2, %ymm2, %ymm2         /* accumulators for A          */
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6         /* accumulators for B          */
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9

        cmp     %rax, %r10
        jae     .Ltail4                     /* row shorter than 16 elems   */

        .p2align 4
/* ---- 16 elements of the row per iteration ------------------------- */
.Lvec:
        /* block 0 : j .. j+3 */
        vmovupd (%r8,%r10,8),   %ymm10      /* x[j..j+3]                   */
        vmovupd (%rsi,%r10,8),  %ymm11      /* A[i][j..j+3]                */
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vmovupd (%rdx,%r10,8),  %ymm11      /* B[i][j..j+3]                */
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6

        /* block 1 : j+4 .. j+7 */
        vmovupd 32(%r8,%r10,8),  %ymm10
        vmovupd 32(%rsi,%r10,8), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        vmovupd 32(%rdx,%r10,8), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7

        /* block 2 : j+8 .. j+11 */
        vmovupd 64(%r8,%r10,8),  %ymm10
        vmovupd 64(%rsi,%r10,8), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm4, %ymm4
        vmovupd 64(%rdx,%r10,8), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm8, %ymm8

        /* block 3 : j+12 .. j+15 */
        vmovupd 96(%r8,%r10,8),  %ymm10
        vmovupd 96(%rsi,%r10,8), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm5, %ymm5
        vmovupd 96(%rdx,%r10,8), %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm9, %ymm9

        add     $16, %r10
        cmp     %rax, %r10
        jb      .Lvec

/* ---- remaining elements, 4 at a time ------------------------------ */
.Ltail4:
        mov     %rdi, %rax
        and     $-4, %rax                   /* rax = n & ~3                */
        cmp     %rax, %r10
        jae     .Ltail1

        .p2align 4
.Ltail4_loop:
        vmovupd (%r8,%r10,8),   %ymm10
        vmovupd (%rsi,%r10,8),  %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vmovupd (%rdx,%r10,8),  %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6

        add     $4, %r10
        cmp     %rax, %r10
        jb      .Ltail4_loop

/* ---- last 0..3 elements, scalar ----------------------------------- */
.Ltail1:
        vxorpd  %xmm12, %xmm12, %xmm12      /* scalar remainder sum (A)    */
        vxorpd  %xmm13, %xmm13, %xmm13      /* scalar remainder sum (B)    */

        cmp     %rdi, %r10
        jae     .Lreduce

        .p2align 4
.Ltail1_loop:
        vmovsd  (%r8,%r10,8),  %xmm10       /* x[j]                        */
        vmovsd  (%rsi,%r10,8), %xmm11       /* A[i][j]                     */
        vmulsd  %xmm10, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm12, %xmm12
        vmovsd  (%rdx,%r10,8), %xmm11       /* B[i][j]                     */
        vmulsd  %xmm10, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm13, %xmm13

        inc     %r10
        cmp     %rdi, %r10
        jb      .Ltail1_loop

/* ---- horizontal reduction and store ------------------------------- */
.Lreduce:
        /* dot = A row . x */
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vhaddpd %ymm2, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm11
        vaddsd  %xmm11, %xmm2, %xmm2
        vaddsd  %xmm12, %xmm2, %xmm2        /* + scalar tail               */

        /* dot = B row . x */
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm6, %ymm6
        vhaddpd %ymm6, %ymm6, %ymm6
        vextractf128 $1, %ymm6, %xmm11
        vaddsd  %xmm11, %xmm6, %xmm6
        vaddsd  %xmm13, %xmm6, %xmm6        /* + scalar tail               */

        /* y[i] = alpha*dotA + beta*dotB */
        vmulsd  %xmm0, %xmm2, %xmm2         /* alpha * dotA                */
        vmulsd  %xmm1, %xmm6, %xmm6         /* beta  * dotB                */
        vaddsd  %xmm6, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)

        /* next row */
        add     $8, %r9
        add     %r11, %rsi
        add     %r11, %rdx
        cmp     %rcx, %r9
        jb      .Lrow

        vzeroupper
.Ldone:
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
