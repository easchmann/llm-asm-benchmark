/*
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  System V AMD64:
 *      %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta,
 *      %rdx = C, %rcx = A
 *
 *  Row-major storage.  For j <= i:
 *      C[i][j]  = beta * C[i][j];
 *      for k = 0 .. m-1:
 *          t        = alpha * A[i][k];          (rounded)
 *          C[i][j] += t * A[j][k];              (rounded), j = 0 .. i
 *
 *  Result is bit-identical to the reference C loop: the accumulation over k
 *  is kept in the required order and NO FMA is used (separate mul and add).
 */

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* n                              */
        movq    %rdx, %r12              /* C                              */
        movq    %rcx, %r13              /* A                              */
        leaq    (,%rdi,8), %r14         /* C row stride = 8*n bytes        */
        leaq    (,%rsi,8), %r15         /* A row stride = 8*m bytes        */

        vmovapd %xmm0, %xmm8            /* alpha (scalar copy)            */
        vmovapd %xmm1, %xmm9            /* beta  (scalar copy)            */
        vbroadcastsd %xmm1, %ymm4       /* beta  (four lanes)             */

        movq    %r12, %r10              /* C row i                        */
        movq    %r13, %r9               /* A row i                        */
        movq    $1, %rdi                /* L = i+1 columns of row i       */

        .p2align 4
.Lrow:
        cmpq    %rbx, %rdi              /* rows i = 0 .. n-1  -> stop when L > n */
        ja      .Ldone

        /* ---------------------------------------------------------------
         * phase 1 : C[i][0 .. L-1] *= beta
         * ------------------------------------------------------------- */
        movq    %r10, %r8               /* write pointer                  */
        movq    %rdi, %rdx              /* elements left                  */
        .p2align 4
.Lsc4:
        cmpq    $4, %rdx
        jb      .Lsc2
        vmovupd (%r8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r8)
        addq    $32, %r8
        subq    $4, %rdx
        jmp     .Lsc4
.Lsc2:
        testq   $2, %rdx
        jz      .Lsc1
        vmovupd (%r8), %xmm5
        vmulpd  %xmm4, %xmm5, %xmm5
        vmovupd %xmm5, (%r8)
        addq    $16, %r8
.Lsc1:
        testq   $1, %rdx
        jz      .Lacc
        vmovsd  (%r8), %xmm5
        vmulsd  %xmm9, %xmm5, %xmm5
        vmovsd  %xmm5, (%r8)

        /* ---------------------------------------------------------------
         * phase 2 : C[i][j] += alpha * A[i][k] * A[j][k],  j = 0 .. i
         * ------------------------------------------------------------- */
.Lacc:
        movq    %r10, %r8               /* &C[i][j0]                      */
        movq    %r13, %r11              /* &A[j0][0]                      */
        movq    %rdi, %rbp              /* columns of row i left          */

        .p2align 4
.Lacc4:
        cmpq    $4, %rbp
        jb      .Lacc2
        leaq    (%r11,%r15), %rax       /* &A[j0+1][0]                    */
        leaq    (%rax,%r15), %rcx       /* &A[j0+2][0]                    */
        leaq    (%rcx,%r15), %rdx       /* &A[j0+3][0]                    */
        vmovupd (%r8), %ymm0            /* acc = C[i][j0..j0+3]           */
        xorl    %esi, %esi              /* k*8 = 0                        */
        testq   %r15, %r15              /* m == 0 ?                       */
        jz      .Lk4e
        .p2align 4
.Lk4:
        vmovsd  (%r9,%rsi), %xmm6       /* A[i][k]                        */
        vmulsd  %xmm8, %xmm6, %xmm6     /* t = alpha * A[i][k]            */
        vbroadcastsd %xmm6, %ymm6       /* t in 4 lanes                   */
        vmovsd  (%r11,%rsi), %xmm2      /* A[j0+0][k]                     */
        vmovhpd (%rax,%rsi), %xmm2, %xmm2       /* A[j0+1][k]             */
        vmovsd  (%rcx,%rsi), %xmm7      /* A[j0+2][k]                     */
        vmovhpd (%rdx,%rsi), %xmm7, %xmm7       /* A[j0+3][k]             */
        vinsertf128 $1, %xmm7, %ymm2, %ymm2     /* 4-strided column       */
        vmulpd  %ymm6, %ymm2, %ymm2     /* t * A[..][k]                   */
        vaddpd  %ymm2, %ymm0, %ymm0     /* acc += ...  (no FMA)           */
        addq    $8, %rsi
        cmpq    %r15, %rsi
        jb      .Lk4
.Lk4e:
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        leaq    (%r11,%r15,4), %r11     /* j0 += 4                        */
        subq    $4, %rbp
        jmp     .Lacc4

.Lacc2:
        cmpq    $2, %rbp
        jb      .Lacc1
        leaq    (%r11,%r15), %rax       /* &A[j0+1][0]                    */
        vmovupd (%r8), %xmm0
        xorl    %esi, %esi
        testq   %r15, %r15
        jz      .Lk2e
        .p2align 4
.Lk2:
        vmovsd  (%r9,%rsi), %xmm6
        vmulsd  %xmm8, %xmm6, %xmm6     /* t = alpha * A[i][k]            */
        vmovddup %xmm6, %xmm6           /* two lanes                      */
        vmovsd  (%r11,%rsi), %xmm2
        vmovhpd (%rax,%rsi), %xmm2, %xmm2
        vmulpd  %xmm6, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        addq    $8, %rsi
        cmpq    %r15, %rsi
        jb      .Lk2
.Lk2e:
        vmovupd %xmm0, (%r8)
        addq    $16, %r8
        leaq    (%r11,%r15,2), %r11     /* j0 += 2                        */
        subq    $2, %rbp
        jmp     .Lacc2

.Lacc1:
        testq   $1, %rbp
        jz      .Lrowend
        vmovsd  (%r8), %xmm0
        xorl    %esi, %esi
        testq   %r15, %r15
        jz      .Lk1e
        .p2align 4
.Lk1:
        vmovsd  (%r9,%rsi), %xmm6
        vmulsd  %xmm8, %xmm6, %xmm6     /* t = alpha * A[i][k]            */
        vmovsd  (%r11,%rsi), %xmm2
        vmulsd  %xmm6, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rsi
        cmpq    %r15, %rsi
        jb      .Lk1
.Lk1e:
        vmovsd  %xmm0, (%r8)

.Lrowend:
        addq    %r14, %r10              /* next C row                     */
        addq    %r15, %r9               /* next A row                     */
        incq    %rdi                    /* L = i+2                        */
        jmp     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
