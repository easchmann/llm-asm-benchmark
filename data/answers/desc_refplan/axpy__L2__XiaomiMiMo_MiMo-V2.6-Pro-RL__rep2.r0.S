/*
 * axpy(long n, double a, const double *x, double *y)
 *   System V AMD64 ABI: n in rdi, a in xmm0, x in rsi, y in rdx.
 *   Computes y[i] = a*x[i] + y[i] for i = 0 .. n-1.
 *   GNU assembler, AT&T syntax, x86-64 Linux (AVX, no AVX-512).
 *
 * Register plan:
 *   rdi = n (original, kept for the scalar end test)
 *   rax = n & -4   (end index of the 4-wide vector part)
 *   rcx = current element index i
 *   rsi = x, rdx = y
 *   ymm0 = a broadcast to all four double lanes (lane 0 is still "a")
 *   ymm1/xmm1 = temporary
 * Only caller-saved registers are used; the stack is never touched.
 */

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    /* Broadcast a (low lane of xmm0) into all four lanes of ymm0. */
    vbroadcastsd %xmm0, %ymm0

    /* rax = n rounded down to a multiple of 4. */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* i = 0 */
    xorl    %ecx, %ecx

    .p2align 4
.Lvec_top:
    /* Vector part: i < rax ?  (tested before the first iteration). */
    cmpq    %rax, %rcx
    jae     .Lscalar_top

    /* y[i..i+3] += a * x[i..i+3] */
    vmovupd (%rsi,%rcx,8), %ymm1        /* load x[i..i+3] (unaligned) */
    vmulpd  %ymm0, %ymm1, %ymm1         /* t = a * x */
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1 /* t = t + y */
    vmovupd %ymm1, (%rdx,%rcx,8)        /* store y[i..i+3] */

    addq    $4, %rcx
    jmp     .Lvec_top

    .p2align 4
.Lscalar_top:
    /* Scalar tail: i < n ?  (loop is rcx == n & -4 here). */
    cmpq    %rdi, %rcx
    jae     .Ldone

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)

    incq    %rcx
    jmp     .Lscalar_top

.Ldone:
    vzeroupper
    ret

    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
