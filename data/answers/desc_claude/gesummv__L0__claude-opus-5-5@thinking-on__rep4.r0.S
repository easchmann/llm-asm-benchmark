    .text
    .globl gesummv
    .type gesummv, @function
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
# rcx = tmp, r8 = x, r9 = y
gesummv:
    pushq   %rbx
    pushq   %r12

    leaq    0(,%rdi,8), %r10        # row stride in bytes
    movq    %rdi, %r12
    andq    $-8, %r12               # n rounded down to multiple of 8
    movq    %rdi, %rbx
    andq    $-4, %rbx               # n rounded down to multiple of 4
    xorq    %r11, %r11              # i = 0

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    xorq    %rax, %rax              # j = 0

.L8:
    cmpq    %r12, %rax
    jge     .L4
    vmovupd (%r8,%rax,8), %ymm8
    vmovupd 32(%r8,%rax,8), %ymm9

    vmulpd  (%rsi,%rax,8), %ymm8, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm9, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    vmulpd  (%rdx,%rax,8), %ymm8, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm9, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $8, %rax
    jmp     .L8

.L4:
    cmpq    %rbx, %rax
    jge     .Lred
    vmovupd (%r8,%rax,8), %ymm8
    vmulpd  (%rsi,%rax,8), %ymm8, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  (%rdx,%rax,8), %ymm8, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    addq    $4, %rax

.Lred:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2     # tmp sum in xmm2
    vextractf128 $1, %ymm4, %xmm7
    vaddpd  %xmm7, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4     # y sum in xmm4

.Ls:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%r8,%rax,8), %xmm6
    vmulsd  (%rsi,%rax,8), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmulsd  (%rdx,%rax,8), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    incq    %rax
    jmp     .Ls

.Ldone:
    vmovsd  %xmm2, (%rcx,%r11,8)    # tmp[i]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm4, %xmm4     # beta * y[i]
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)     # y[i]

    addq    %r10, %rsi
    addq    %r10, %rdx
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
