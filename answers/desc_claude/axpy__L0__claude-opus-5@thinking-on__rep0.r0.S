/* call-id: 993780 */
/* void axpy(long n, double a, const double *x, double *y)
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 * y[i] = a * x[i] + y[i]
 *
 * Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

    .text
    .globl  axpy
    .type   axpy, @function
    .p2align 4
axpy:
    vbroadcastsd %xmm0, %ymm1       /* ymm1 = { a, a, a, a } */
    xorl    %eax, %eax              /* i = 0 */

    /* ---- main loop: 16 doubles per iteration ---- */
    leaq    -15(%rdi), %r9          /* while (i < n-15) ; <=0 if n < 16 */
    cmpq    %r9, %rax
    jge     .Lcheck4
    .p2align 4
.Lloop16:
    vmulpd    (%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
    vaddpd    (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  96(%rdx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm2,   (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    vmovupd %ymm4, 64(%rdx,%rax,8)
    vmovupd %ymm5, 96(%rdx,%rax,8)
    addq    $16, %rax
    cmpq    %r9, %rax
    jl      .Lloop16

    /* ---- 4 doubles per iteration ---- */
.Lcheck4:
    leaq    -3(%rdi), %r9           /* while (i < n-3) */
    cmpq    %r9, %rax
    jge     .Lcheck1
    .p2align 4
.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .Lloop4

    /* ---- scalar tail ---- */
.Lcheck1:
    cmpq    %rdi, %rax
    jge     .Ldone
    .p2align 4
.Lloop1:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm2
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .Lloop1

.Ldone:
    vzeroupper
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
