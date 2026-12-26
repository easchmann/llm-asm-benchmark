/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  tsteps=rdi  n=rsi  A=rdx  B=rcx
 *
 *   repeat tsteps times:
 *       B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
 *       A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
 *
 * Elements 0 and n-1 of both arrays are never read for the summation of
 * themselves nor written; the sums use only in-range elements (for i=n-2
 * the element n-1 is read, which is inside the array).
 *
 * kf=bash gcc -c jacobi1d.S
 */

        .text

/* ------------------------------------------------------------------
 * STEP4 - one complete sweep, AVX2, 4 elements / iteration.
 *         src : base register of the source array
 *         dst : base register of the destination array
 *         in  : r15 = n, ymm0 = {3.0,3.0,3.0,3.0}
 *         out : clobbers rax, rdi, r8, r9, r10, r11, xmm/ymm
 * ------------------------------------------------------------------ */
        .macro  STEP4  src, dst
        movq    %r15, %rax              /* n                     */
        subq    $2, %rax                /* N = n-2 interior elems */
        movq    %rax, %r11
        shrq    $2, %r11                /* N/4 vector iterations  */
        andl    $3, %eax                /* N%4 scalar tail        */
        movq    \src, %r8               /* &src[i-1]               */
        leaq    8(\src), %r9            /* &src[i]                 */
        leaq    16(\src), %r10          /* &src[i+1]               */
        leaq    8(\dst), %rdi           /* &dst[i]                 */
        testq   %r11, %r11
        jz      2f
        .p2align 4
1:      vmovupd (%r8), %ymm1
        vaddpd  (%r9), %ymm1, %ymm1     /* src[i-1] + src[i]      */
        vaddpd  (%r10), %ymm1, %ymm1    /*        + src[i+1]      */
        vdivpd  %ymm0, %ymm1, %ymm1     /*        / 3.0           */
        vmovupd %ymm1, (%rdi)
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %rdi
        decq    %r11
        jnz     1b
2:      testl   %eax, %eax
        jz      4f
3:      vmovsd  (%r8), %xmm1
        vaddsd  (%r9), %xmm1, %xmm1
        vaddsd  (%r10), %xmm1, %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi)
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %rdi
        decl    %eax
        jnz     3b
4:
        .endm

/* ------------------------------------------------------------------
 * STEP2 - one complete sweep, SSE2 (2 doubles / iteration).
 *         xmm0 = {3.0,3.0}
 * ------------------------------------------------------------------ */
        .macro  STEP2  src, dst
        movq    %r15, %rax
        subq    $2, %rax
        movq    %rax, %r11
        shrq    $1, %r11                /* N/2 vector iterations  */
        andl    $1, %eax                /* N%2 scalar tail        */
        movq    \src, %r8
        leaq    8(\src), %r9
        leaq    16(\src), %r10
        leaq    8(\dst), %rdi
        testq   %r11, %r11
        jz      2f
        .p2align 4
1:      movupd  (%r8), %xmm1
        addpd   (%r9), %xmm1
        addpd   (%r10), %xmm1
        divpd   %xmm0, %xmm1
        movupd  %xmm1, (%rdi)
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %rdi
        decq    %r11
        jnz     1b
2:      testl   %eax, %eax
        jz      4f
3:      movsd   (%r8), %xmm1
        addsd   (%r9), %xmm1
        addsd   (%r10), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdi)
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %rdi
        decl    %eax
        jnz     3b
4:
        .endm

/* ------------------------------------------------------------------ */
        .p2align 6
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r12              /* A                   */
        movq    %rcx, %r13              /* B                   */
        movq    %rdi, %r14              /* tsteps              */
        movq    %rsi, %r15              /* n                   */

        /* trivial / degenerate inputs: nothing to do */
        cmpq    $3, %r15
        jl      .Lret
        testq   %r14, %r14
        jle     .Lret

        /* ---- CPU feature detection: AVX2 + OS support for YMM ---- */
        movl    $1, %eax                /* cpuid: saves ebx in rbx */
        cpuid
        testl   $(1 << 27), %ecx        /* OSXSAVE                 */
        jz      .Lsse
        testl   $(1 << 28), %ecx        /* AVX                     */
        jz      .Lsse
        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                /* XCR0: SSE state + AVX   */
        cmpl    $6, %eax
        jne     .Lsse
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $(1 << 5), %ebx         /* AVX2                    */
        jz      .Lsse

        /* ==================== AVX2 kernel ==================== */
        leaq    .Lthree(%rip), %rax
        vbroadcastsd (%rax), %ymm0
        .p2align 4
.Lvloop:
        STEP4   %r12, %r13              /* B <- A                */
        STEP4   %r13, %r12              /* A <- B                */
        decq    %r14
        jnz     .Lvloop
        vzeroupper
        jmp     .Lret

        /* ==================== SSE2 kernel ==================== */
        .p2align 4
.Lsse:
        leaq    .Lthree(%rip), %rax
        movsd   (%rax), %xmm0
        shufpd  $0, %xmm0, %xmm0        /* xmm0 = {3.0, 3.0}     */
        .p2align 4
.Lsloop:
        STEP2   %r12, %r13              /* B <- A                */
        STEP2   %r13, %r12              /* A <- B                */
        decq    %r14
        jnz     .Lsloop

.Lret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.Lthree:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
