    .text
    .globl gesummv
    .type gesummv, @function
# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
gesummv:
    pushq   %rbx
    leaq    (,%rdi,8), %r10          # row stride in bytes
    xorl    %r11d, %r11d             # i = 0

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2      # tmp acc 0
    vxorpd  %ymm3, %ymm3, %ymm3      # tmp acc 1
    vxorpd  %ymm4, %ymm4, %ymm4      # y acc 0
    vxorpd  %ymm5, %ymm5, %ymm5      # y acc 1
    xorl    %eax, %eax               # j = 0

.L8:
    leaq    8(%rax), %rbx
    cmpq    %rdi, %rbx
    jg      .L4
    vmovupd (%r8,%rax,8), %ymm6
    vmovupd 32(%r8,%rax,8), %ymm7
    vmulpd  (%rsi,%rax,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm7, %ymm9
    vaddpd  %ymm9, %ymm3, %ymm3
    vmulpd  (%rdx,%rax,8), %ymm6, %ymm10
    vaddpd  %ymm10, %ymm4, %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm7, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5
    movq    %rbx, %rax
    jmp     .L8

.L4:
    leaq    4(%rax), %rbx
    cmpq    %rdi, %rbx
    jg      .Lred
    vmovupd (%r8,%rax,8), %ymm6
    vmulpd  (%rsi,%rax,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  (%rdx,%rax,8), %ymm6, %ymm10
    vaddpd  %ymm10, %ymm4, %ymm4
    movq    %rbx, %rax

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

.Ls:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%r8,%rax,8), %xmm6
    vmulsd  (%rsi,%rax,8), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmulsd  (%rdx,%rax,8), %xmm6, %xmm8
    vaddsd  %xmm8, %xmm4, %xmm4
    incq    %rax
    jmp     .Ls

.Ldone:
    vmovsd  %xmm2, (%rcx,%r11,8)     # tmp[i]
    vmulsd  %xmm0, %xmm2, %xmm2      # alpha * tmp[i]
    vmulsd  %xmm1, %xmm4, %xmm4      # beta * y[i]
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)      # y[i]

    addq    %r10, %rsi
    addq    %r10, %rdx
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    popq    %rbx
    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
