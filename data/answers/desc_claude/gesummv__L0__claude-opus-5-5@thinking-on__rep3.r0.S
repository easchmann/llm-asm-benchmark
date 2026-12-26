    .text
    .globl gesummv
    .type gesummv, @function
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
# rcx = tmp, r8 = x, r9 = y
gesummv:
    xorq    %r10, %r10              # i = 0
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # tmp acc 0
    vxorpd  %ymm3, %ymm3, %ymm3     # tmp acc 1
    vxorpd  %ymm4, %ymm4, %ymm4     # y acc 0
    vxorpd  %ymm5, %ymm5, %ymm5     # y acc 1
    xorq    %r11, %r11              # j = 0

.L8:
    leaq    8(%r11), %rax
    cmpq    %rdi, %rax
    jg      .L4
    vmovupd (%r8,%r11,8), %ymm6
    vmovupd 32(%r8,%r11,8), %ymm7
    vmulpd  (%rsi,%r11,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  32(%rsi,%r11,8), %ymm7, %ymm9
    vaddpd  %ymm9, %ymm3, %ymm3
    vmulpd  (%rdx,%r11,8), %ymm6, %ymm10
    vaddpd  %ymm10, %ymm4, %ymm4
    vmulpd  32(%rdx,%r11,8), %ymm7, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5
    movq    %rax, %r11
    jmp     .L8

.L4:
    leaq    4(%r11), %rax
    cmpq    %rdi, %rax
    jg      .Lred
    vmovupd (%r8,%r11,8), %ymm6
    vmulpd  (%rsi,%r11,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  (%rdx,%r11,8), %ymm6, %ymm10
    vaddpd  %ymm10, %ymm4, %ymm4
    movq    %rax, %r11

.Lred:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

.Ltail:
    cmpq    %rdi, %r11
    jge     .Ldone
    vmovsd  (%r8,%r11,8), %xmm6
    vmulsd  (%rsi,%r11,8), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm6, %xmm8
    vaddsd  %xmm8, %xmm4, %xmm4
    incq    %r11
    jmp     .Ltail

.Ldone:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp
    vmulsd  %xmm1, %xmm4, %xmm4     # beta * y
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)     # y[i]

    leaq    (%rsi,%rdi,8), %rsi     # next row of A
    leaq    (%rdx,%rdi,8), %rdx     # next row of B
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
