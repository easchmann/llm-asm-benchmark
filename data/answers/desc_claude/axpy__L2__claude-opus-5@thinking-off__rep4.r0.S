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

    vbroadcastsd %xmm0, %ymm1        /* ymm1 = {a,a,a,a} */

    movq    %rdi, %rcx
    andq    $-16, %rcx               /* rcx = n rounded down to multiple of 16 */
    xorq    %rax, %rax
    jz      .Lafter16

.Lloop16:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)

    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, 32(%rdx,%rax,8)

    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vaddpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, 64(%rdx,%rax,8)

    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
    vaddpd  96(%rdx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, 96(%rdx,%rax,8)

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Lafter16:
    /* remaining count = n - rax ; process 4 at a time */
    movq    %rdi, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     .Lafter4

.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Lafter4:
    cmpq    %rdi, %rax
    jae     .Lcleanup_done

.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Lcleanup_done:
    vzeroupper
.Ldone:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
