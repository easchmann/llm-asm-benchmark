    .text
    .globl scal
    .type scal, @function

/* void scal(long n, double a, double *x)
 *   rdi = n, xmm0 = a, rsi = x
 */
scal:
    testq   %rdi, %rdi
    jle     .Ldone_noavx

    vbroadcastsd %xmm0, %ymm1       /* ymm1 = {a,a,a,a} */

    xorq    %rax, %rax              /* i = 0 */

    /* ---- main loop: 16 doubles per iteration ---- */
    movq    %rdi, %rdx
    andq    $-16, %rdx
    jz      .Ltail4_setup

.Lloop16:
    vmulpd    (%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
    vmovupd %ymm2,   (%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    vmovupd %ymm4, 64(%rsi,%rax,8)
    vmovupd %ymm5, 96(%rsi,%rax,8)
    addq    $16, %rax
    cmpq    %rdx, %rax
    jb      .Lloop16

.Ltail4_setup:
    /* ---- 4 doubles per iteration ---- */
    movq    %rdi, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jae     .Ltail1

.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lloop4

.Ltail1:
    /* ---- scalar remainder ---- */
    cmpq    %rdi, %rax
    jae     .Ldone

.Lloop1:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Ldone:
    vzeroupper
.Ldone_noavx:
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
