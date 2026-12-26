    .text
    .globl axpy
    .type axpy, @function
# void axpy(long n, double a, const double *x, double *y)
# rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
    vbroadcastsd %xmm0, %ymm15          # ymm15 = {a,a,a,a}
    xorl    %eax, %eax                  # i = 0

    movq    %rdi, %rcx
    andq    $-16, %rcx                  # rcx = n rounded down to multiple of 16
    jz      .Lvec4

.Lloop16:
    vmulpd  (%rsi,%rax,8), %ymm15, %ymm0
    vmulpd  32(%rsi,%rax,8), %ymm15, %ymm1
    vmulpd  64(%rsi,%rax,8), %ymm15, %ymm2
    vmulpd  96(%rsi,%rax,8), %ymm15, %ymm3
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  32(%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  64(%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  96(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm0, (%rdx,%rax,8)
    vmovupd %ymm1, 32(%rdx,%rax,8)
    vmovupd %ymm2, 64(%rdx,%rax,8)
    vmovupd %ymm3, 96(%rdx,%rax,8)
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Lvec4:
    movq    %rdi, %rcx
    andq    $-4, %rcx                   # rcx = n rounded down to multiple of 4
    cmpq    %rcx, %rax
    jae     .Lscalar

.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm15, %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Lscalar:
    cmpq    %rdi, %rax
    jae     .Ldone

.Lloop1:
    vmulsd  (%rsi,%rax,8), %xmm15, %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
