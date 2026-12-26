/* axpy: y[i] = a*x[i] + y[i]
 *
 * System V AMD64 arguments:
 *   rdi  = n      (long, number of elements)
 *   xmm0 = a      (double scalar)
 *   rsi  = x      (const double *)
 *   rdx  = y      (double *)
 *
 * Uses SSE2/AVX/AVX2 only (no AVX-512, no FMA).
 * call-id: 722608
 */

    .text
    .globl  axpy
    .type   axpy, @function
    .p2align 4
axpy:
    testq   %rdi, %rdi
    jle     .Ldone                  /* nothing to do for n <= 0 */

    /* ymm0 = { a, a, a, a }; xmm0 low lane still holds a for scalar tail */
    vbroadcastsd %xmm0, %ymm0

    xorq    %rax, %rax              /* i = 0 */

    /* ---- main loop: 8 doubles (2 x ymm) per iteration ---- */
    movq    %rdi, %r8
    andq    $-8, %r8                /* r8 = n rounded down to multiple of 8 */
    jz      .Ltail4

    .p2align 4
.Lloop8:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd 32(%rsi,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  32(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm1, (%rdx,%rax,8)
    vmovupd %ymm2, 32(%rdx,%rax,8)
    addq    $8, %rax
    cmpq    %r8, %rax
    jb      .Lloop8

.Ltail4:
    movq    %rdi, %rcx
    subq    %rax, %rcx              /* rcx = elements remaining */

    /* ---- one 4-wide block if possible ---- */
    cmpq    $4, %rcx
    jb      .Ltail2
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx

.Ltail2:
    /* ---- one 2-wide block if possible ---- */
    cmpq    $2, %rcx
    jb      .Ltail1
    vmovupd (%rsi,%rax,8), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vaddpd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovupd %xmm1, (%rdx,%rax,8)
    addq    $2, %rax
    subq    $2, %rcx

.Ltail1:
    /* ---- final 0 or 1 scalar element ---- */
    testq   %rcx, %rcx
    jz      .Lend
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)

.Lend:
    vzeroupper
.Ldone:
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
