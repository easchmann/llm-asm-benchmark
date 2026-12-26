/*
 *      void syrk(long n, long m, double alpha, double beta,
 *                double *C, const double *A);
 *
 *   System V AMD64 ABI:
 *       rdi = n   rsi = m
 *       xmm0 = alpha   xmm1 = beta
 *       rdx = C   rcx = A
 *
 *   C : n x n, A : n x m, both row-major.
 *   Only the lower triangle of C (j <= i) is touched.
 *
 *   Algorithm (identical arithmetic to the reference loop nest):
 *       for i = 0 .. n-1
 *           C[i, 0..i] *= beta
 *           for k = 0 .. m-1
 *               t  = alpha * A[i, k]                 (rounded once)
 *               C[i, j] += t * A[j, k]  ,  j = 0 .. i
 *
 *   The order of the accumulated adds for every single element is exactly
 *   k = 0, 1, ..., m-1, so every result bit is the same as the plain C
 *   implementation.  (No FMA is used, so no re-rounding is introduced.)
 *
 *   Register map
 *      r14 = n              r13 = m
 *      rbp = 8*n            r8  = 8*m          r9 = 3*8*m
 *      r15 = &A[0][0]       rdi = &C[i][0]     rsi = &A[i][0]
 *      rbx = i+1 (length of the current row)
 *      r11 = &C[i][jb]      rcx = &A[jb  ][k]  rdx = &A[jb+4][k]
 *      rax = &A[i][k]       r10 = k counter    r12 = block / tail counter
 *      xmm12 = alpha        ymm13 = beta broadcast
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14              /* n                      */
        movq    %rsi, %r13              /* m                      */
        movq    %rdx, %rdi              /* &C[0][0]               */
        movq    %rcx, %r15              /* &A[0][0]               */

        testq   %r14, %r14              /* nothing to do if n<=0  */
        jle     .Lret

        vmovsd  %xmm0, %xmm12           /* scalar alpha           */
        vbroadcastsd %xmm1, %ymm13      /* beta, beta, beta, beta */

        movq    %r13, %r8
        shlq    $3, %r8                 /* r8 = 8*m  (A row stride)  */
        leaq    (%r8,%r8,2), %r9        /* r9 = 3*r8                 */
        movq    %r14, %rbp
        shlq    $3, %rbp                /* rbp = 8*n (C row stride)  */

        movq    %r15, %rsi              /* rsi = &A[0][0]            */
        movq    $1, %rbx                /* rbx = i+1 = 1             */

        .p2align 4
.Lrow:
        /* ------------------------------------------------------------
         *  C[i, 0 .. i]  *=  beta       (i = rbx-1)
         * ------------------------------------------------------------ */
        movq    %rbx, %rax
        movq    %rdi, %rcx              /* p = &C[i][0]             */
        shrq    $2, %rax                /* 4 elements at a time     */
        je      .Lscale_tail
        .p2align 4
.Lscale_vec:
        vmovupd (%rcx), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        addq    $32, %rcx
        decq    %rax
        jne     .Lscale_vec
.Lscale_tail:
        movq    %rbx, %rax
        andq    $3, %rax                /* remaining 0..3 elements  */
        je      .Lscale_done
.Lscale_s:
        vmovsd  (%rcx), %xmm0
        vmulsd  %xmm13, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        decq    %rax
        jne     .Lscale_s
.Lscale_done:

        testq   %r13, %r13              /* m <= 0: nothing to add   */
        jle     .Lrow_next

        /* ------------------------------------------------------------
         *  C[i, j] += alpha * A[i,k] * A[j,k] ,  j = 0 .. i
         *
         *  Eight values of j at a time (two ymm accumulators).  For fixed
         *  j the additions are performed for k = 0,1,...,m-1 in that order,
         *  exactly like the reference code.
         * ------------------------------------------------------------ */
        movq    %rbx, %r12
        shrq    $3, %r12                /* number of 8-wide blocks  */
        je      .Lupd_tail

        movq    %rdi, %r11              /* r11 = &C[i][jb]          */
        movq    %r15, %rcx              /* rcx = &A[jb][0]  (jb=0)  */
        .p2align 4
.Lblk:
        leaq    (%rcx,%r8,4), %rdx      /* rdx = &A[jb+4][0]        */
        movq    %rsi, %rax              /* rax = &A[i][0]           */
        movq    %r13, %r10              /* k counter = m            */

        vmovupd (%r11), %ymm4           /* acc0 = C[i, jb   .. jb+3]*/
        vmovupd 32(%r11), %ymm5         /* acc1 = C[i, jb+4 .. jb+7]*/

        .p2align 4
.Lk:
        vmulsd  %xmm12, (%rax), %xmm3   /* t = alpha * A[i][k]      */
        vbroadcastsd %xmm3, %ymm3

        /* column A[jb .. jb+3, k] -- strided, packed into ymm0 */
        vmovsd  (%rcx), %xmm0                   /* jb   */
        vmovhpd (%rcx,%r8), %xmm0, %xmm0        /* jb+1 */
        vmovsd  (%rcx,%r8,2), %xmm1             /* jb+2 */
        vmovhpd (%rcx,%r9), %xmm1, %xmm1        /* jb+3 */
        vinsertf128 $1, %xmm1, %ymm0, %ymm0

        /* column A[jb+4 .. jb+7, k] -- strided, packed into ymm1 */
        vmovsd  (%rdx), %xmm1
        vmovhpd (%rdx,%r8), %xmm1, %xmm1
        vmovsd  (%rdx,%r8,2), %xmm2
        vmovhpd (%rdx,%r9), %xmm2, %xmm2
        vinsertf128 $1, %xmm2, %ymm1, %ymm1

        vmulpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm5, %ymm5

        addq    $8, %rax                /* next k                   */
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %r10
        jne     .Lk

        vmovupd %ymm4, (%r11)
        vmovupd %ymm5, 32(%r11)

        /* next j block: jb += 8  ->  rcx += 8*(8*m) - 8*m */
        leaq    (%rcx,%r8,8), %rcx
        subq    %r8, %rcx
        addq    $64, %r11
        decq    %r12
        jne     .Lblk

        /* ------------------------------------------------------------
         *  tail: the remaining w = (i+1) & 7 columns, coded scalar
         * ------------------------------------------------------------ */
.Lupd_tail:
        movq    %rbx, %r12
        andq    $7, %r12                /* 0..7 leftover columns    */
        je      .Lrow_next

        movq    %rbx, %rax
        andq    $-8, %rax               /* jb = len & ~7            */
        leaq    (%rdi,%rax,8), %r11     /* &C[i][jb]                */
        imulq   %r8, %rax
        addq    %r15, %rax              /* &A[jb][0]                */
        .p2align 4
.Ltail:
        vmovsd  (%r11), %xmm4           /* acc = C[i][jb]           */
        movq    %rsi, %rdx              /* &A[i][0]                 */
        movq    %rax, %rcx              /* &A[jb][0]                */
        movq    %r13, %r10
        .p2align 4
.Ltail_k:
        vmulsd  %xmm12, (%rdx), %xmm3   /* alpha * A[i][k]          */
        vmulsd  %xmm3, (%rcx), %xmm3    /* * A[jb][k]               */
        vaddsd  %xmm3, %xmm4, %xmm4     /* acc += ...               */
        addq    $8, %rdx
        addq    $8, %rcx
        decq    %r10
        jne     .Ltail_k
        vmovsd  %xmm4, (%r11)
        addq    $8, %r11                /* next column              */
        addq    %r8, %rax               /* next row of A            */
        decq    %r12
        jne     .Ltail

        /* ------------------------------------------------------------
         *  next row
         * ------------------------------------------------------------ */
.Lrow_next:
        addq    %r8, %rsi               /* &A[i+1][0]               */
        addq    %rbp, %rdi              /* &C[i+1][0]               */
        incq    %rbx                    /* length = i+2             */
        cmpq    %r14, %rbx
        jle     .Lrow

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
