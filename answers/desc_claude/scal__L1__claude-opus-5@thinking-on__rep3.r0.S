    .text
    .globl  scal
    .type   scal, @function
scal:
    /* rdi = n, xmm0 = a, rsi = x */
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1        /* ymm1 = {a,a,a,a} */
    xorl    %eax, %eax               /* i = 0 */

    movq    %rdi, %rcx
    andq    $-16, %rcx               /* n rounded down to multiple of 16 */
    jz      .Lcheck4

    .p2align 4
.L16:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
    vmovupd %ymm2, (%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    vmovupd %ymm4, 64(%rsi,%rax,8)
    vmovupd %ymm5, 96(%rsi,%rax,8)
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .L16

.Lcheck4:
    movq    %rdi, %rcx
    andq    $-4, %rcx                /* n rounded down to multiple of 4 */
    cmpq    %rcx, %rax
    jae     .Ltail

    .p2align 4
.L4:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .L4

.Ltail:
    cmpq    %rdi, %rax
    jae     .Lend

    .p2align 4
.L1:
    vmulsd  (%rsi,%rax,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .L1

.Lend:
    vzeroupper
.Ldone:
    ret
    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
