/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]      (row-major L, lower triangle)
 *
 * x86-64 System V, GNU assembler (AT&T syntax).
 * Uses AVX/AVX2 (256-bit packed double) SSE2-style scalar ops, no AVX-512.
 */

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* n                         */
        leaq    (,%rdi,8), %rbp         /* stride between L rows (b) */
        movq    %rsi, %r14              /* running L row pointer     */
        movq    %rdx, %r12              /* x base pointer            */
        movq    %rcx, %r13              /* running y pointer         */
        xorl    %eax, %eax              /* i = 0                     */
        testq   %r15, %r15
        jle     .Ldone

/* ------------------------------------------------------------------
 * Row loop:  compute y[i] = dot(L[i, 0..i], x[0..i])
 *   rsi = current position inside the L row   (scratch)
 *   rdx = current position inside x           (scratch)
 *   rbx = number of elements still to process
 *   ymm0..ymm7 : accumulators (8 x 4 doubles)
 *   xmm10      : scalar tail accumulator
 * ---------------------------------------------------------------- */
.Lrow:
        leaq    1(%rax), %rbx           /* length = i+1              */

        /* clear accumulators */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %xmm10, %xmm10, %xmm10
        xorpd   %xmm10, %xmm10          /* keep gas happy / zero     */

        movq    %r14, %rsi
        movq    %r12, %rdx

        cmpq    $32, %rbx
        jb      .Lt16

/* ---- main vector loop: 32 elements (256 bytes of L, 256 of x) ---- */
        .p2align 4
.Lbig:
        vmovupd  0(%rsi), %ymm8
        vmovupd  0(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm0, %ymm0

        vmovupd  32(%rsi), %ymm8
        vmovupd  32(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm1, %ymm1

        vmovupd  64(%rsi), %ymm8
        vmovupd  64(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm2, %ymm2

        vmovupd  96(%rsi), %ymm8
        vmovupd  96(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm3, %ymm3

        vmovupd  128(%rsi), %ymm8
        vmovupd  128(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm4, %ymm4

        vmovupd  160(%rsi), %ymm8
        vmovupd  160(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm5, %ymm5

        vmovupd  192(%rsi), %ymm8
        vmovupd  192(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm6, %ymm6

        vmovupd  224(%rsi), %ymm8
        vmovupd  224(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm7, %ymm7

        leaq     256(%rsi), %rsi
        leaq     256(%rdx), %rdx
        subq     $32, %rbx
        cmpq     $32, %rbx
        jae      .Lbig

/* ---- tail: 16 elements ---- */
.Lt16:
        cmpq    $16, %rbx
        jb      .Lt8
        vmovupd  0(%rsi), %ymm8
        vmovupd  0(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm2, %ymm2
        vmovupd  32(%rsi), %ymm8
        vmovupd  32(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm3, %ymm3
        leaq     64(%rsi), %rsi
        leaq     64(%rdx), %rdx
        subq     $16, %rbx

/* ---- tail: 8 elements ---- */
.Lt8:
        cmpq    $8, %rbx
        jb      .Lt4
        vmovupd  0(%rsi), %ymm8
        vmovupd  0(%rdx), %ymm9
        vmulpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm2, %ymm2
        leaq     32(%rsi), %rsi
        leaq     32(%rdx), %rdx
        subq     $8, %rbx

/* ---- tail: 4 elements (128-bit, upper half of ymm8 is zeroed) ---- */
.Lt4:
        cmpq    $4, %rbx
        jb      .Lt1
        vmovupd  0(%rsi), %xmm8
        vmovupd  0(%rdx), %xmm9
        vmulpd   %xmm9, %xmm8, %xmm8     /* ymm8 = [prod, 0 0 0]      */
        vaddpd   %ymm8, %ymm3, %ymm3     /* upper half is zero        */
        leaq     16(%rsi), %rsi
        leaq     16(%rdx), %rdx
        subq     $4, %rbx

/* ---- tail: 0..3 elements, scalar ---- */
.Lt1:
        testq   %rbx, %rbx
        jz      .Lreduce
        .p2align 4
.Lsc:
        vmovsd  0(%rsi), %xmm8
        vmovsd  0(%rdx), %xmm9
        vmulsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm10, %xmm10
        leaq    8(%rsi), %rsi
        leaq    8(%rdx), %rdx
        decq    %rbx
        jnz     .Lsc

/* ---- horizontal reduction and store y[i] ---- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm8   /* [c d]                     */
        vaddpd  %xmm8, %xmm0, %xmm0     /* [a+c b+d]                 */
        vhaddpd %xmm0, %xmm0, %xmm0     /* low = a+b+c+d             */
        vaddsd  %xmm10, %xmm0, %xmm0    /* plus scalar tail          */
        vmovsd  %xmm0, (%r13)           /* y[i]                      */

/* ---- next row ---- */
        addq    %rbp, %r14              /* L row += n                */
        addq    $8, %r13                /* y++                       */
        incq    %rax
        cmpq    %r15, %rax
        jb      .Lrow

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
