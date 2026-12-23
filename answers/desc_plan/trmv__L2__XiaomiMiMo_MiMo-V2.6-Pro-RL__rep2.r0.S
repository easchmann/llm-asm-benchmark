/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y = L*x for an n x n lower-triangular matrix L stored in
 * row-major order (element (i,j) at index i*n + j).  Only the entries
 * with j <= i are read; the rest are ignored.  x and y have n elements,
 * no two of the arrays overlap, n >= 1.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 * Uses AVX (256-bit packed double) + VEX-128 scalar; no AVX-512.
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ----  register setup  ------------------------------------- */
        movq    %rdi, %rbx              /* %rbx = n                    */
        movq    %rsi, %r12              /* %r12 = L (base)             */
        movq    %rdx, %r13              /* %r13 = x (base)             */
        movq    %rcx, %r14              /* %r14 = y (base)             */

        shlq    $3, %rdi                /* %rdi = row stride of L = 8*n */

        movq    %r12, %r15              /* %r15 = start of current L row */
        movq    %r14, %rcx              /* %rcx = running pointer y[i]  */
        xorl    %r9d, %r9d              /* %r9 = row index i = 0        */

        /* ----  outer loop over the rows  --------------------------- */
        .p2align 4
.Lrow:
        movq    %r15, %rsi              /* %rsi walks through L row i   */
        movq    %r13, %rdx              /* %rdx walks through x         */
        leaq    1(%r9), %r8             /* remaining terms = i+1        */

        vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc1 */
        vxorpd  %xmm8, %xmm8, %xmm8     /* scalar tail accumulator */

        cmpq    $8, %r8
        jb      .Lcheck4

        /* ----  Loop A: 8 elements / iteration, 2 x 4 doubles  ------ */
        .p2align 4
.Lloop8:
        vmovupd (%rsi),     %ymm2
        vmovupd 32(%rsi),   %ymm3
        vmovupd (%rdx),     %ymm4
        vmovupd 32(%rdx),   %ymm5
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %r8
        cmpq    $8, %r8
        jae     .Lloop8

        /* ----  Loop B: 4 elements / iteration (at most once)  ------ */
.Lcheck4:
        cmpq    $4, %r8
        jb      .Lscalar
        vmovupd (%rsi), %ymm2
        vmovupd (%rdx), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %r8

        /* ----  Loop C: scalar tail, 0..3 elements  ----------------- */
.Lscalar:
        testq   %r8, %r8
        jz      .Lreduce
        .p2align 4
.Lsc:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%rdx), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm8, %xmm8
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jnz     .Lsc

        /* ----  horizontal reduction and store y[i]  ---------------- */
.Lreduce:
        vaddpd      %ymm1, %ymm0, %ymm0          /* 4-lane partial sum */
        vextractf128 $1, %ymm0, %xmm6
        vaddpd      %xmm6, %xmm0, %xmm0          /* 2 lanes: a0+a2, a1+a3 */
        vunpckhpd   %xmm0, %xmm0, %xmm6          /* lane0 = a1+a3         */
        vaddsd      %xmm6, %xmm0, %xmm0          /* full vector sum       */
        vaddsd      %xmm8, %xmm0, %xmm0          /* plus scalar tail      */
        vmovsd      %xmm0, (%rcx)                /* y[i] = ...            */

        addq    $8, %rcx                /* next output element        */
        addq    %rdi, %r15              /* next row of L  (+8*n bytes) */
        incq    %r9
        cmpq    %rbx, %r9
        jb      .Lrow

        /* ----  epilogue  ------------------------------------------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   trmv, .-trmv
        .section        .note.GNU-stack,"",@progbits
