    .text
    .globl gesummv
    .type gesummv, @function
# rdi = n, xmm0 = alpha, xmm1 = beta
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
gesummv:
    testq   %rdi, %rdi
    jle     .Ldone
    xorq    %r10, %r10              # i = 0
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # A acc 0
    vxorpd  %ymm3, %ymm3, %ymm3     # B acc 0
    vxorpd  %ymm4, %ymm4, %ymm4     # A acc 1
    vxorpd  %ymm5, %ymm5, %ymm5     # B acc 1
    xorq    %rax, %rax              # j = 0

.Lj8:
    leaq    8(%rax), %r11
    cmpq    %rdi, %r11
    jg      .Lj4
    vmovupd (%r8,%rax,8), %ymm6
    vmovupd 32(%r8,%rax,8), %ymm7
    vmulpd  (%rsi,%rax,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm7, %ymm9
    vaddpd  %ymm9, %ymm4, %ymm4
    vmulpd  (%rdx,%rax,8), %ymm6, %ymm10
    vaddpd  %ymm10, %ymm3, %ymm3
    vmulpd  32(%rdx,%rax,8), %ymm7, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5
    movq    %r11, %rax
    jmp     .Lj8

.Lj4:
    leaq    4(%rax), %r11
    cmpq    %rdi, %r11
    jg      .Lreduce
    vmovupd (%r8,%rax,8), %ymm6
    vmulpd  (%rsi,%rax,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  (%rdx,%rax,8), %ymm6, %ymm10
    vaddpd  %ymm10, %ymm3, %ymm3
    movq    %r11, %rax

.Lreduce:
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3

.Lj1:
    cmpq    %rdi, %rax
    jge     .Lstore
    vmovsd  (%r8,%rax,8), %xmm6
    vmulsd  (%rsi,%rax,8), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmulsd  (%rdx,%rax,8), %xmm6, %xmm8
    vaddsd  %xmm8, %xmm3, %xmm3
    incq    %rax
    jmp     .Lj1

.Lstore:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = (A x)[i]
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)     # y[i]

    leaq    (%rsi,%rdi,8), %rsi     # next row of A
    leaq    (%rdx,%rdi,8), %rdx     # next row of B
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

.Ldone:
    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
