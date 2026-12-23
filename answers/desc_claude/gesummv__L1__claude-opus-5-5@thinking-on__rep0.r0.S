    .text
    .globl gesummv
    .type gesummv, @function
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
# rcx = tmp, r8 = x, r9 = y
gesummv:
    testq   %rdi, %rdi
    jle     .Ldone_ret

    pushq   %rbx
    pushq   %r12

    leaq    (,%rdi,8), %r11        # row stride in bytes
    movq    %rdi, %r12
    andq    $-4, %r12              # n rounded down to multiple of 4
    xorq    %r10, %r10             # i = 0

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2    # accA
    vxorpd  %ymm3, %ymm3, %ymm3    # accB
    xorq    %rax, %rax             # j = 0
    testq   %r12, %r12
    jz      .Lreduce

.Lvec:
    vmovupd (%r8,%rax,8), %ymm4
    vmulpd  (%rsi,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %rax
    cmpq    %r12, %rax
    jl      .Lvec

.Lreduce:
    # horizontal sum ymm2 -> xmm2 (low)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    # horizontal sum ymm3 -> xmm3 (low)
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    cmpq    %rdi, %rax
    jge     .Lstore

.Lscalar:
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  (%rsi,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%rax,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar

.Lstore:
    vmovsd  %xmm2, (%rcx,%r10,8)   # tmp[i]
    vmulsd  %xmm0, %xmm2, %xmm2    # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3    # beta * y[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)    # y[i]

    addq    %r11, %rsi             # next row of A
    addq    %r11, %rdx             # next row of B
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    vzeroupper
    popq    %r12
    popq    %rbx
.Ldone_ret:
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
