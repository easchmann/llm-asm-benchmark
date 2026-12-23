    .text
    .globl axpy
    .type axpy, @function

/* void axpy(long n, double a, const double *x, double *y)
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 *   rdx = y
 */
axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1        /* ymm1 = a a a a */

    movq    %rdi, %rax
    andq    $-16, %rax               /* count of elements in 16-wide body */
    jz      .Ltail8

    xorq    %rcx, %rcx
.Lloop16:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd 32(%rsi,%rcx,8), %ymm3
    vmovupd 64(%rsi,%rcx,8), %ymm4
    vmovupd 96(%rsi,%rcx,8), %ymm5

    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5

    vaddpd  (%rdx,%rcx,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rcx,8), %ymm3, %ymm3
    vaddpd  64(%rdx,%rcx,8), %ymm4, %ymm4
    vaddpd  96(%rdx,%rcx,8), %ymm5, %ymm5

    vmovupd %ymm2, (%rdx,%rcx,8)
    vmovupd %ymm3, 32(%rdx,%rcx,8)
    vmovupd %ymm4, 64(%rdx,%rcx,8)
    vmovupd %ymm5, 96(%rdx,%rcx,8)

    addq    $16, %rcx
    cmpq    %rax, %rcx
    jb      .Lloop16
    jmp     .Ltail8_entry

.Ltail8:
    xorq    %rcx, %rcx
.Ltail8_entry:
    /* remaining = n - rcx, process 8 at a time */
    movq    %rdi, %rax
    subq    %rcx, %rax
    cmpq    $8, %rax
    jb      .Ltail4

    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd 32(%rsi,%rcx,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rdx,%rcx,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rcx,8), %ymm3, %ymm3
    vmovupd %ymm2, (%rdx,%rcx,8)
    vmovupd %ymm3, 32(%rdx,%rcx,8)
    addq    $8, %rcx

.Ltail4:
    movq    %rdi, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jb      .Ltail2

    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx,%rcx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rcx,8)
    addq    $4, %rcx

.Ltail2:
    movq    %rdi, %rax
    subq    %rcx, %rax
    cmpq    $2, %rax
    jb      .Ltail1

    vmovupd (%rsi,%rcx,8), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  (%rdx,%rcx,8), %xmm2, %xmm2
    vmovupd %xmm2, (%rdx,%rcx,8)
    addq    $2, %rcx

.Ltail1:
    cmpq    %rdi, %rcx
    jae     .Lend

    vmovsd  (%rsi,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdx,%rcx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rcx,8)

.Lend:
    vzeroupper
.Ldone:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
