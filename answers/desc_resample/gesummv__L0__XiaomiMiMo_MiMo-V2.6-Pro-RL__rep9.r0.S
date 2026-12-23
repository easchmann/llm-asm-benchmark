/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *      n -> rdi, alpha -> xmm0, beta -> xmm1,
 *      A -> rsi, B -> rdx, tmp -> rcx, x -> r8, y -> r9
 *
 * Y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
 * (A, B row-major; x, tmp, y length n; n >= 1)
 *
 * Inner loop sums with 4-wide AVX registers (8 elements at a time),
 * plus a 4-wide epilogue and a scalar tail of n & 3 elements.
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        vmovapd %xmm0, %xmm14           /* keep alpha              */
        vmovapd %xmm1, %xmm15           /* keep beta               */

        leaq    (,%rdi,8), %rbx         /* row stride in bytes     */
        movq    %rsi, %r10              /* A: base of current row  */
        movq    %rdx, %r11              /* B: base of current row  */
        movq    %rcx, %r12              /* tmp pointer (advances)  */
        movq    %r9,  %r13              /* y pointer   (advances)  */
        movq    %rdi, %rsi              /* rows still to do        */
        movq    %rdi, %r9
        andq    $3, %r9                 /* scalar tail length      */

        .p2align 4
.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2     /* A accumulator group 0   */
        vxorpd  %ymm3, %ymm3, %ymm3     /* A accumulator group 1   */
        vxorpd  %ymm4, %ymm4, %ymm4     /* B accumulator group 0   */
        vxorpd  %ymm5, %ymm5, %ymm5     /* B accumulator group 1   */
        vxorpd  %xmm10, %xmm10, %xmm10  /* scalar tail acc. (A)    */
        vxorpd  %xmm11, %xmm11, %xmm11  /* scalar tail acc. (B)    */

        xorq    %rax, %rax              /* byte offset within row  */
        movq    %rdi, %rdx
        shrq    $2, %rdx                /* number of 4-wide vectors*/
        jz      .Lscalar_tail
        cmpq    $2, %rdx
        jb      .Lvec4

        .p2align 4
.Lvec8:                                 /* 8 elements per pass     */
        vmovupd (%r8,%rax),  %ymm6      /* x[j..j+3]               */
        vmovupd 32(%r8,%rax), %ymm7     /* x[j+4..j+7]             */
        vmovupd (%r10,%rax), %ymm0      /* A[i][j..j+3]            */
        vmovupd 32(%r10,%rax), %ymm1    /* A[i][j+4..j+7]          */
        vmulpd  %ymm6, %ymm0, %ymm0
        vmulpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm3, %ymm3
        vmovupd (%r11,%rax), %ymm8      /* B[i][j..j+3]            */
        vmovupd 32(%r11,%rax), %ymm9    /* B[i][j+4..j+7]          */
        vmulpd  %ymm6, %ymm8, %ymm8
        vmulpd  %ymm7, %ymm9, %ymm9
        vaddpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm9, %ymm5, %ymm5
        addq    $64, %rax
        subq    $2, %rdx
        cmpq    $2, %rdx
        jae     .Lvec8

.Lvec4:                                 /* possible leftover vector*/
        testb   $1, %dl
        jz      .Lscalar_tail
        vmovupd (%r8,%rax),  %ymm6
        vmovupd (%r10,%rax), %ymm0
        vmovupd (%r11,%rax), %ymm8
        vmulpd  %ymm6, %ymm0, %ymm0
        vmulpd  %ymm6, %ymm8, %ymm8
        vaddpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm4, %ymm4
        addq    $32, %rax

        .p2align 4
.Lscalar_tail:                          /* n & 3 remaining elements*/
        movq    %r9, %rdx
        testq   %rdx, %rdx
        jz      .Lreduce
.Lscalar_loop:
        vmovsd  (%r10,%rax), %xmm12
        vmulsd  (%r8,%rax),  %xmm12, %xmm12
        vaddsd  %xmm12, %xmm10, %xmm10
        vmovsd  (%r11,%rax), %xmm13
        vmulsd  (%r8,%rax),  %xmm13, %xmm13
        vaddsd  %xmm13, %xmm11, %xmm11
        addq    $8, %rax
        decq    %rdx
        jnz     .Lscalar_loop

        .p2align 4
.Lreduce:                               /* horizontal add + finish */
        vaddpd  %ymm3, %ymm2, %ymm2     /* A: 4 partial sums       */
        vaddpd  %ymm5, %ymm4, %ymm4     /* B: 4 partial sums       */
        vextractf128 $1, %ymm2, %xmm0
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm0, %xmm2, %xmm0     /* [a0, a1]                */
        vaddpd  %xmm1, %xmm4, %xmm1     /* [b0, b1]                */
        vunpckhpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0     /* a = dot(A[i], x)        */
        vunpckhpd %xmm1, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1     /* b = dot(B[i], x)        */
        vaddsd  %xmm10, %xmm0, %xmm0    /* plus scalar tail        */
        vaddsd  %xmm11, %xmm1, %xmm1

        vmovsd  %xmm0, (%r12)           /* tmp[i] = a              */
        vmulsd  %xmm14, %xmm0, %xmm0    /* alpha * tmp[i]          */
        vmulsd  %xmm15, %xmm1, %xmm1    /* beta  * y_i             */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13)           /* y[i]                    */

        addq    %rbx, %r10              /* next row of A           */
        addq    %rbx, %r11              /* next row of B           */
        addq    $8, %r12
        addq    $8, %r13
        decq    %rsi
        jnz     .Lrow

        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
