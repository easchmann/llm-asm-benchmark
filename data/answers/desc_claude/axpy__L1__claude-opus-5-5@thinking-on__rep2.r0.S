    .text
    .globl  axpy
    .type   axpy, @function
# void axpy(long n, double a, const double *x, double *y)
# n -> %rdi, a -> %xmm0, x -> %rsi, y -> %rdx
axpy:
    vbroadcastsd %xmm0, %ymm1          # ymm1 = {a,a,a,a}  (AVX2 reg form)
    xorq    %rax, %rax                 # i = 0

    movq    %rdi, %rcx
    andq    $-8, %rcx                  # rcx = n rounded down to multiple of 8
    jz      .Lblock4

.Lloop8:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm2, (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .Lloop8

.Lblock4:
    movq    %rdi, %rcx
    subq    %rax, %rcx                 # remaining
    cmpq    $4, %rcx
    jb      .Ltail
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone
.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
