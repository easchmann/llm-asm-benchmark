/* void scal(long n, double a, double *x)
 *   n   -> %rdi
 *   a   -> %xmm0
 *   x   -> %rsi
 *
 * x[i] <- a * x[i]   for i = 0 .. n-1
 */

    .text
    .globl  scal
    .type   scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Ldone                  /* n >= 1 guaranteed, but be safe */

    vbroadcastsd %xmm0, %ymm1       /* ymm1 = { a, a, a, a } */

    /* ---- main loop: 16 doubles per iteration ---- */
    movq    %rdi, %rcx
    shrq    $4, %rcx                /* rcx = n / 16 */
    jz      .Ltail8

    .p2align 4
.Lloop16:
    vmulpd    (%rsi), %ymm1, %ymm2
    vmulpd  32(%rsi), %ymm1, %ymm3
    vmulpd  64(%rsi), %ymm1, %ymm4
    vmulpd  96(%rsi), %ymm1, %ymm5
    vmovupd %ymm2,   (%rsi)
    vmovupd %ymm3, 32(%rsi)
    vmovupd %ymm4, 64(%rsi)
    vmovupd %ymm5, 96(%rsi)
    addq    $128, %rsi
    decq    %rcx
    jnz     .Lloop16

.Ltail8:
    andq    $15, %rdi               /* remaining elements: 0 .. 15 */
    jz      .Ldone

    /* ---- 8 doubles ---- */
    cmpq    $8, %rdi
    jb      .Ltail4
    vmulpd    (%rsi), %ymm1, %ymm2
    vmulpd  32(%rsi), %ymm1, %ymm3
    vmovupd %ymm2,   (%rsi)
    vmovupd %ymm3, 32(%rsi)
    addq    $64, %rsi
    subq    $8, %rdi
    jz      .Ldone

.Ltail4:
    /* ---- 4 doubles ---- */
    cmpq    $4, %rdi
    jb      .Ltail2
    vmulpd  (%rsi), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi
    subq    $4, %rdi
    jz      .Ldone

.Ltail2:
    /* ---- 2 doubles ---- */
    cmpq    $2, %rdi
    jb      .Ltail1
    vmulpd  (%rsi), %xmm1, %xmm2
    vmovupd %xmm2, (%rsi)
    addq    $16, %rsi
    subq    $2, %rdi
    jz      .Ldone

.Ltail1:
    /* ---- 1 double ---- */
    vmulsd  (%rsi), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi)

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
