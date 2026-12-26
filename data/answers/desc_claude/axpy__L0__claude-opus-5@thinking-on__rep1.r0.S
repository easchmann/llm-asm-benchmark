/* axpy: y[i] = a * x[i] + y[i]   for i in [0, n)
 *
 * System V AMD64 argument mapping:
 *   rdi  = n       (long)
 *   xmm0 = a       (double)
 *   rsi  = x       (const double *)
 *   rdx  = y       (double *)
 *
 * Uses SSE2/AVX/AVX2 only (no AVX-512, no FMA).
 */

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    testq   %rdi, %rdi
    jle     .Ldone                      /* nothing to do for n <= 0 */

    vbroadcastsd %xmm0, %ymm0           /* ymm0 = { a, a, a, a } */

    xorq    %rax, %rax                  /* i = 0 */

    /* ---- main loop: 16 elements (4 x ymm) per iteration ---- */
    movq    %rdi, %rcx
    andq    $-16, %rcx                  /* rcx = n & ~15 */
    jz      .Ltail4

.Lloop16:
    vmulpd    (%rsi,%rax,8), %ymm0, %ymm1
    vmulpd  32(%rsi,%rax,8), %ymm0, %ymm2
    vmulpd  64(%rsi,%rax,8), %ymm0, %ymm3
    vmulpd  96(%rsi,%rax,8), %ymm0, %ymm4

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

    /* ---- 4 elements (1 x ymm) per iteration ---- */
.Ltail4:
    movq    %rdi, %rcx
    andq    $-4, %rcx                   /* rcx = n & ~3 */
    cmpq    %rcx, %rax
    jae     .Ltail1

.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

    /* ---- scalar remainder (0..3 elements) ---- */
.Ltail1:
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
