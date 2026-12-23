# void axpy(long n, double a, const double *x, double *y)
#   n -> %rdi, a -> %xmm0, x -> %rsi, y -> %rdx
# Computes y[i] = a * x[i] + y[i] with separate multiply and add.
# FMA is not used because it is not in the allowed set and would round differently.

    .text
    .globl  axpy
    .type   axpy, @function
    .p2align 4
axpy:
    vbroadcastsd %xmm0, %ymm0          # ymm0 = {a,a,a,a}
    xorl    %eax, %eax                 # i = 0

    movq    %rdi, %rcx
    andq    $-16, %rcx                 # rcx = n rounded down to a multiple of 16
    jz      .Lblk4

    .p2align 4
.Lloop16:
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm1
    vmulpd  32(%rsi,%rax,8), %ymm0, %ymm2
    vmulpd  64(%rsi,%rax,8), %ymm0, %ymm3
    vmulpd  96(%rsi,%rax,8), %ymm0, %ymm4
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  32(%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  64(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  96(%rdx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm1, (%rdx,%rax,8)
    vmovupd %ymm2, 32(%rdx,%rax,8)
    vmovupd %ymm3, 64(%rdx,%rax,8)
    vmovupd %ymm4, 96(%rdx,%rax,8)
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Lblk4:
    movq    %rdi, %rcx
    andq    $-4, %rcx                  # rcx = n rounded down to a multiple of 4
    cmpq    %rcx, %rax
    jae     .Lscalar

.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Lscalar:
    cmpq    %rdi, %rax
    jae     .Ldone

.Lloop1:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
