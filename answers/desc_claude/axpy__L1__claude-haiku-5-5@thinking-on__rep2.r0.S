/* axpy.S - y[i] = a * x[i] + y[i] for i in [0, n)
 *
 * void axpy(long n, double a, const double *x, double *y);
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 * Uses AVX (VEX-encoded) only. Multiply and add are separate
 * instructions, so results match a C expression a*x[i] + y[i]
 * compiled without FP contraction. Unaligned accesses are fine.
 */

    .text
    .globl axpy
    .type  axpy, @function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0          /* ymm0 = {a, a, a, a} */

    movq    %rdi, %rcx
    andq    $-8, %rcx                  /* rcx = n rounded down to multiple of 8 */
    xorl    %eax, %eax                 /* rax = i */

    /* Main loop: 8 doubles per iteration */
.Lloop8:
    cmpq    %rcx, %rax
    jge     .Lcheck4
    vmovupd     (%rsi,%rax,8), %ymm1
    vmovupd   32(%rsi,%rax,8), %ymm2
    vmulpd      %ymm0, %ymm1, %ymm1    /* ymm1 = a * x[i..i+3] */
    vmulpd      %ymm0, %ymm2, %ymm2    /* ymm2 = a * x[i+4..i+7] */
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd    32(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd     %ymm1, (%rdx,%rax,8)
    vmovupd     %ymm2, 32(%rdx,%rax,8)
    addq    $8, %rax
    jmp     .Lloop8

    /* At most one block of 4 remains */
.Lcheck4:
    leaq    4(%rax), %r8
    cmpq    %rdi, %r8
    ja      .Ltail
    vmovupd     (%rsi,%rax,8), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx,%rax,8)
    addq    $4, %rax

    /* Scalar tail: at most 3 elements */
.Ltail:
    cmpq    %rdi, %rax
    jae     .Lend
    vmovsd      (%rsi,%rax,8), %xmm1
    vmulsd      %xmm0, %xmm1, %xmm1
    vaddsd      (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx,%rax,8)
    incq    %rax
    jmp     .Ltail

.Lend:
    vzeroupper                         /* clear upper ymm state before returning */
.Ldone:
    ret

    .size  axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
