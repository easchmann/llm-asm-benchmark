/* axpy: y[i] = a*x[i] + y[i],  i = 0 .. n-1
 *
 * System V AMD64 calling convention:
 *   rdi  = n      (long)
 *   xmm0 = a      (double)
 *   rsi  = x      (const double *)
 *   rdx  = y      (double *)
 *
 * AVX/AVX2 only (no AVX-512, no FMA).
 * call-id: 481790
 */

    .text
    .globl  axpy
    .type   axpy, @function
    .p2align 4
axpy:
    test    %rdi, %rdi
    jle     .Lret                   /* nothing to do for n <= 0          */

    /* ymm0 = { a, a, a, a } (vbroadcastsd reg->reg form is AVX2)        */
    vbroadcastsd %xmm0, %ymm0

    xorq    %rax, %rax              /* i = 0                             */

    /* ---------- main loop: 16 doubles (4 x ymm) per iteration -------- */
    movq    %rdi, %rcx
    andq    $-16, %rcx              /* rcx = n rounded down to mult of 16 */
    jz      .Lblk4

    .p2align 4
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

    /* ---------- block loop: 4 doubles (1 x ymm) per iteration -------- */
.Lblk4:
    movq    %rdi, %rcx
    andq    $-4, %rcx               /* rcx = n rounded down to mult of 4  */
    cmpq    %rcx, %rax
    jae     .Lscalar

    .p2align 4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

    /* ---------- scalar remainder: 0..3 elements ---------------------- */
.Lscalar:
    cmpq    %rdi, %rax
    jae     .Ldone

    .p2align 4
.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1     /* low lane of ymm0 still holds a    */
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Ldone:
    vzeroupper
.Lret:
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
