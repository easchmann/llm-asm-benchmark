/* axpy: y = a*x + y, double precision
 * void axpy(long n, double a, const double *x, double *y)
 *   n   -> %rdi
 *   a   -> %xmm0
 *   x   -> %rsi
 *   y   -> %rdx
 * x86-64 System V, AVX/AVX2 (no AVX-512, no FMA required)
 */

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    testq   %rdi, %rdi
    jle     .Ldone                      /* n <= 0: nothing to do */

    vbroadcastsd %xmm0, %ymm0           /* ymm0 = { a, a, a, a } */
    xorq    %rax, %rax                  /* index i = 0 */

    /* ---- main loop: 16 doubles (4 x ymm) per iteration ---- */
    movq    %rdi, %rcx
    andq    $-16, %rcx                  /* rcx = n rounded down to 16 */
    jz      .Lcheck4

.Lloop16:
    vmovupd   (%rsi,%rax,8), %ymm1
    vmovupd 32(%rsi,%rax,8), %ymm2
    vmovupd 64(%rsi,%rax,8), %ymm3
    vmovupd 96(%rsi,%rax,8), %ymm4

    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4

    vaddpd    (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  32(%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  64(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  96(%rdx,%rax,8), %ymm4, %ymm4

    vmovupd %ymm1,   (%rdx,%rax,8)
    vmovupd %ymm2, 32(%rdx,%rax,8)
    vmovupd %ymm3, 64(%rdx,%rax,8)
    vmovupd %ymm4, 96(%rdx,%rax,8)

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Lcheck4:
    /* ---- 4 doubles (1 x ymm) per iteration ---- */
    movq    %rdi, %rcx
    andq    $-4, %rcx                   /* rcx = n rounded down to 4 */
    cmpq    %rcx, %rax
    jae     .Lscalar

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Lscalar:
    /* ---- remaining 0..3 elements, one at a time ---- */
    cmpq    %rdi, %rax
    jae     .Lend

.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Lend:
    vzeroupper
.Ldone:
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
