    .text
    .globl scal
    .type scal, @function
scal:
    /* rdi = n, xmm0 = a, rsi = x */
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1       /* ymm1 = a in all 4 lanes */

    movq    %rdi, %rcx
    xorq    %rax, %rax              /* index */

    /* main loop: 16 doubles per iteration */
    movq    %rcx, %rdx
    andq    $-16, %rdx
    jz      .Lloop4_setup
.Lloop16:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
    vmovupd %ymm2, (%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    vmovupd %ymm4, 64(%rsi,%rax,8)
    vmovupd %ymm5, 96(%rsi,%rax,8)
    addq    $16, %rax
    cmpq    %rdx, %rax
    jb      .Lloop16

.Lloop4_setup:
    movq    %rcx, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jae     .Ltail
.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lloop4

.Ltail:
    cmpq    %rcx, %rax
    jae     .Lend
.Ltailloop:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jb      .Ltailloop

.Lend:
    vzeroupper
.Ldone:
    ret
    .size scal, .-scal
