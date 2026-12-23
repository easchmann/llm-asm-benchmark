/*
 *  void mvt(long n, double *x1, double *x2,
 *           const double *y_1, const double *y_2, const double *A);
 *
 *  System V AMD64 ABI:
 *      %rdi = n   %rsi = x1   %rdx = x2
 *      %rcx = y_1 %r8  = y_2  %r9  = A   (n x n, row-major)
 *
 *      x1[i] += sum_j A[i*n + j] * y_1[j]
 *      x2[i] += sum_j A[j*n + i] * y_2[j]
 *
 *  Only AVX (subset of SSE2/AVX/AVX2) encodings are used, no external calls.
 *
 *  Loop 1 streams rows of A sequentially while reducing over j.
 *  Loop 2 streams rows of A sequentially as well (j is the outer loop, i the
 *  inner one), updating x2 in ymm/xmm chunks, which keeps the accumulation
 *  order over j identical to the scalar reference.
 */

        .text
        .p2align 4
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* n                                   */
        movq    %rsi, %r13              /* x1                                  */
        movq    %rdx, %r14              /* x2                                  */
        movq    %rcx, %rbp              /* y_1                                 */
        movq    %r8,  %rbx              /* y_2                                 */
        movq    %r9,  %r15              /* A                                   */

        testq   %r12, %r12
        jle     .Lret

        movq    %r12, %r9
        shlq    $3, %r9                 /* row stride = 8*n bytes              */

/* ------------------------------------------------------------------ */
/*  x1[i] += sum_j A[i*n+j] * y_1[j]                                   */
/* ------------------------------------------------------------------ */
        movq    %r15, %rcx              /* A row cursor                        */
        movq    %r12, %r8               /* i counter = n                       */

        .p2align 4
.L1_row:
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator registers               */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm5, %xmm5, %xmm5     /* accumulator for the scalar tail      */

        movq    %rcx, %rsi              /* A cursor                            */
        movq    %rbp, %rdi              /* y_1 cursor                          */
        movq    %r12, %r10
        movq    %r10, %r11
        andq    $7, %r11                /* tail count (0..7)                   */
        shrq    $3, %r10                /* number of 8-element iterations      */
        jz      .L1_tail

        .p2align 4
.L1_loop8:
        vmovupd (%rsi), %ymm2
        vmulpd  (%rdi), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm3
        vmulpd  32(%rdi), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1

        addq    $64, %rsi
        addq    $64, %rdi
        decq    %r10
        jnz     .L1_loop8

.L1_tail:
        cmpq    $4, %r11
        jb      .L1_tail1
        vmovupd (%rsi), %ymm2
        vmulpd  (%rdi), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %r11

.L1_tail1:
        testq   %r11, %r11
        jz      .L1_reduce
.L1_scal:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%rdi), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %r11
        jnz     .L1_scal

.L1_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0            /* 4 partial sums              */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0            /* 2 partial sums              */
        vshufpd $1, %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0            /* total sum                   */
        vaddsd  %xmm5, %xmm0, %xmm0            /* + scalar tail               */
        vaddsd  (%r13), %xmm0, %xmm0           /* + x1[i]                     */
        vmovsd  %xmm0, (%r13)

        addq    $8, %r13
        addq    %r9, %rcx                       /* next row of A               */
        decq    %r8
        jnz     .L1_row

/* ------------------------------------------------------------------ */
/*  x2[i] += sum_j A[j*n+i] * y_2[j]                                   */
/*  j is the outer loop, so every row of A is read sequentially;       */
/*  each x2 element accumulates the products in increasing j order.    */
/* ------------------------------------------------------------------ */
        movq    %r15, %rcx              /* A row cursor                        */
        movq    %rbx, %rdi              /* y_2 cursor                          */
        movq    %r12, %r8               /* j counter = n                       */

        .p2align 4
.L2_row:
        vbroadcastsd (%rdi), %ymm7      /* four copies of y_2[j]               */

        movq    %r14, %rsi              /* x2 cursor                           */
        movq    %rcx, %r10              /* A cursor                            */
        movq    %r12, %r11
        movq    %r11, %rax
        andq    $7, %r11                /* tail count (0..7)                   */
        shrq    $3, %rax                /* 8-element iterations                */
        jz      .L2_tail

        .p2align 4
.L2_loop8:
        vmovupd (%r10), %ymm0
        vmulpd  %ymm7, %ymm0, %ymm0
        vaddpd  (%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)

        vmovupd 32(%r10), %ymm1
        vmulpd  %ymm7, %ymm1, %ymm1
        vaddpd  32(%rsi), %ymm1, %ymm1
        vmovupd %ymm1, 32(%rsi)

        addq    $64, %r10
        addq    $64, %rsi
        decq    %rax
        jnz     .L2_loop8

.L2_tail:
        cmpq    $4, %r11
        jb      .L2_t2
        vmovupd (%r10), %ymm0
        vmulpd  %ymm7, %ymm0, %ymm0
        vaddpd  (%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %r10
        addq    $32, %rsi
        subq    $4, %r11

.L2_t2:
        cmpq    $2, %r11
        jb      .L2_t1
        vmovupd (%r10), %xmm0
        vmulpd  %xmm7, %xmm0, %xmm0
        vaddpd  (%rsi), %xmm0, %xmm0
        vmovupd %xmm0, (%rsi)
        addq    $16, %r10
        addq    $16, %rsi
        subq    $2, %r11

.L2_t1:
        testq   %r11, %r11
        jz      .L2_next
        vmovsd  (%r10), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vaddsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)

.L2_next:
        addq    %r9, %rcx               /* next row of A                       */
        addq    $8, %rdi                /* next y_2 element                    */
        decq    %r8
        jnz     .L2_row

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
