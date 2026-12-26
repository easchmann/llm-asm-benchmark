# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    vmovapd %xmm0, %xmm14          # alpha
    vmovapd %xmm1, %xmm15          # beta
    leaq    (,%rdi,8), %r10        # row stride in bytes
    movq    %rdi, %rcx
    andq    $-4, %rcx              # vectorizable length
    xorq    %r11, %r11             # i = 0
.Lrow:
    vxorpd  %xmm2, %xmm2, %xmm2    # acc A (ymm)
    vxorpd  %xmm3, %xmm3, %xmm3    # acc B (ymm)
    xorq    %rax, %rax             # j = 0
    cmpq    %rcx, %rax
    jge     .Lreduce
.Lvec:
    vmovupd (%r8,%rax,8), %ymm6
    vmulpd  (%rsi,%rax,8), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  (%rdx,%rax,8), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lvec
.Lreduce:
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3
    cmpq    %rdi, %rax
    jge     .Lstore
.Ltail:
    vmovsd  (%r8,%rax,8), %xmm6
    vmulsd  (%rsi,%rax,8), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmulsd  (%rdx,%rax,8), %xmm6, %xmm8
    vaddsd  %xmm8, %xmm3, %xmm3
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail
.Lstore:
    vmulsd  %xmm14, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)
    addq    %r10, %rsi
    addq    %r10, %rdx
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow
    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
