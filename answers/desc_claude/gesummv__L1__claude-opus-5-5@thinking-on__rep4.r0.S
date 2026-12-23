    .text
    .globl gesummv
    .type gesummv, @function
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
# rcx = tmp, r8 = x, r9 = y
gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r11
    andq    $-4, %r11              # r11 = n rounded down to multiple of 4
    xorl    %eax, %eax             # i = 0

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2    # acc A
    vxorpd  %ymm3, %ymm3, %ymm3    # acc B
    xorl    %r10d, %r10d           # j = 0

.Lvec:
    cmpq    %r11, %r10
    jge     .Lvec_end
    vmovupd (%r8,%r10,8), %ymm4
    vmulpd  (%rsi,%r10,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r10,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %r10
    jmp     .Lvec

.Lvec_end:
    # horizontal reduce ymm2 -> xmm2 (scalar)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    # horizontal reduce ymm3 -> xmm3
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

.Ltail:
    cmpq    %rdi, %r10
    jge     .Ltail_end
    vmovsd  (%r8,%r10,8), %xmm4
    vmulsd  (%rsi,%r10,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r10,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %r10
    jmp     .Ltail

.Ltail_end:
    vmovsd  %xmm2, (%rcx,%rax,8)   # tmp[i]
    vmulsd  %xmm0, %xmm2, %xmm2    # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3    # beta * y[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)    # y[i]

    leaq    (%rsi,%rdi,8), %rsi    # next row of A
    leaq    (%rdx,%rdi,8), %rdx    # next row of B
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow

    vzeroupper
.Ldone:
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
