/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 arguments:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each time step:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
 * Boundary elements 0 and n-1 are only read, never written.
 *
 * Implementation: AVX 4-wide packed double blocks over the n-2 interior
 * elements, followed by a scalar tail of (n-2) & 3 elements.  Continuous
 * pointer walking: rax always points at src[i-1], r11 at dst[i].
 *
 * Assembly plan notes / fixes:
 *  - Everything in the plan is implemented as described; no mistakes found
 *    in the bounds math (vector block k reads src[4k..4k+5] and writes
 *    dst[4k+1..4k+4], which stay inside 0..n-1 and 1..n-2 respectively).
 */

/* sweep src -> dst : dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0, i = 1..n-2
 * Uses: r15 = number of 4-wide blocks, r14 = scalar tail count (0..3),
 *       ymm15/xmm15 = broadcast 3.0, rax/r11 = walkers, r8 = counter. */
.macro sweep src, dst
        movq    \src, %rax              /* &src[i-1]  */
        leaq    8(\dst), %r11           /* &dst[i]    */
        movq    %r15, %r8               /* blocks     */
        testq   %r8, %r8
        jz      2f
1:
        vmovupd 0(%rax), %ymm0          /* src[i-1 .. i+2] */
        vmovupd 8(%rax), %ymm1          /* src[i   .. i+3] */
        vmovupd 16(%rax), %ymm2         /* src[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm3     /* (a+b), left to right order */
        vaddpd  %ymm2, %ymm3, %ymm3     /* +c                   */
        vdivpd  %ymm15, %ymm3, %ymm3    /* exact division by 3.0 */
        vmovupd %ymm3, 0(%r11)          /* dst[i .. i+3]        */
        addq    $32, %rax
        addq    $32, %r11
        decq    %r8
        jnz     1b
2:
        movq    %r14, %r8               /* tail count */
        testq   %r8, %r8
        jz      4f
3:
        vmovsd  0(%rax), %xmm0          /* src[i-1] */
        vaddsd  8(%rax), %xmm0, %xmm0   /* + src[i]   */
        vaddsd  16(%rax), %xmm0, %xmm0  /* + src[i+1] */
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r11)          /* dst[i] */
        addq    $8, %rax
        addq    $8, %r11
        decq    %r8
        jnz     3b
4:
.endm

        .text
        .p2align 4
        .globl jacobi1d
        .type jacobi1d, @function
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Spec guarantees n >= 3 and tsteps >= 1; guard anyway. */
        cmpq    $3, %rsi
        jl      .Ldone
        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %rbx              /* tsteps counter */
        movq    %rdx, %r12              /* A base */
        movq    %rcx, %r13              /* B base */

        leaq    -2(%rsi), %r8           /* N = n-2 interior elements */
        movq    %r8, %r15
        shrq    $2, %r15                /* blocks = N >> 2 */
        andq    $3, %r8                 /* tail   = N & 3  */
        movq    %r8, %r14

        vbroadcastsd .Lthree(%rip), %ymm15

        .p2align 4
.Ltloop:
        sweep   %r12, %r13              /* B <- A */
        sweep   %r13, %r12              /* A <- B */
        decq    %rbx
        jnz     .Ltloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size jacobi1d, .-jacobi1d

        .section .rodata
        .align 8
.Lthree:
        .double 3.0
