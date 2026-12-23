    .text
    .globl  dot
    .type   dot, @function
# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y ; result in xmm0
dot:
    vxorpd  %xmm0, %xmm0, %xmm0         # s = 0.0
    xorl    %eax, %eax                  # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx                   # n rounded down to multiple of 4
    jz      .Ltail

    .p2align 4
.Lloop4:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  8(%rsi,%rax,8), %xmm2
    vmulsd  8(%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  16(%rsi,%rax,8), %xmm3
    vmulsd  16(%rdx,%rax,8), %xmm3, %xmm3
    vmovsd  24(%rsi,%rax,8), %xmm4
    vmulsd  24(%rdx,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone
.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Ldone:
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
