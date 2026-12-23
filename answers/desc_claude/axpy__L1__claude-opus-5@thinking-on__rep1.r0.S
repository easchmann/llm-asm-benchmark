/* axpy: y[i] <- a*x[i] + y[i], i = 0..n-1
 *
 * System V AMD64 calling convention:
 *   rdi  = n      (long)
 *   xmm0 = a      (double)
 *   rsi  = x      (const double *)
 *   rdx  = y      (double *)
 *
 * Uses only SSE2/AVX/AVX2 (no FMA, no AVX-512).
 */

    .text
    .globl  axpy
    .type   axpy, @function
    .p2align 4
axpy:
    testq   %rdi, %rdi
    jle     .Ldone                      /* nothing to do for n <= 0 */

    vbroadcastsd %xmm0, %ymm1           /* ymm1 = { a, a, a, a } */
    xorq    %rax, %rax                  /* i = 0 */

    /* ---- main loop: 16 doubles (4 x ymm) per iteration ---- */
    movq    %rdi, %rcx
    andq    $-16, %rcx                  /* rcx = n & ~15 */
    jz      .Lblk4_init

    .p2align 4
.Lloop16:
    vmulpd  (%rsi,%rax,8),   %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5

    vaddpd  (%rdx,%rax,8),   %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  96(%rdx,%rax,8), %ymm5, %ymm5

    vmovupd %ymm2, (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    vmovupd %ymm4, 64(%rdx,%rax,8)
    vmovupd %ymm5, 96(%rdx,%rax,8)

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

    /* ---- 4 doubles (1 x ymm) per iteration ---- */
.Lblk4_init:
    movq    %rdi, %rcx
    andq    $-4, %rcx                   /* rcx = n & ~3 */
    cmpq    %rcx, %rax
    jae     .Ltail

    .p2align 4
.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

    /* ---- scalar tail (0..3 elements) ---- */
.Ltail:
    cmpq    %rdi, %rax
    jae     .Lend

    .p2align 4
.Lloop1:
    vmulsd  (%rsi,%rax,8), %xmm1, %xmm2
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Lend:
    vzeroupper
.Ldone:
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
