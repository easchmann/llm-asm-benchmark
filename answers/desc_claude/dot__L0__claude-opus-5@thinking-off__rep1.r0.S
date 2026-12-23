    .text
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
dot:
    vxorpd  %xmm0, %xmm0, %xmm0
    testq   %rdi, %rdi
    jle     .Ldone

    vxorpd  %ymm1, %ymm1, %ymm1
    vmovapd %ymm1, %ymm2
    vmovapd %ymm1, %ymm3
    vmovapd %ymm1, %ymm4

    movq    %rdi, %rcx
    xorq    %rax, %rax          # index i

    # ---- main loop: 16 elements per iteration ----
    movq    %rcx, %r8
    andq    $-16, %r8           # r8 = n rounded down to multiple of 16
    jz      .Ltail8
.Lloop16:
    vmovupd 0(%rsi,%rax,8),  %ymm5
    vmovupd 32(%rsi,%rax,8), %ymm6
    vmovupd 64(%rsi,%rax,8), %ymm7
    vmovupd 96(%rsi,%rax,8), %ymm8
    vmulpd  0(%rdx,%rax,8),  %ymm5, %ymm5
    vmulpd  32(%rdx,%rax,8), %ymm6, %ymm6
    vmulpd  64(%rdx,%rax,8), %ymm7, %ymm7
    vmulpd  96(%rdx,%rax,8), %ymm8, %ymm8
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    addq    $16, %rax
    cmpq    %r8, %rax
    jb      .Lloop16

.Ltail8:
    # ---- 8-element block ----
    movq    %rcx, %r9
    subq    %rax, %r9           # remaining
    cmpq    $8, %r9
    jb      .Ltail4
    vmovupd 0(%rsi,%rax,8),  %ymm5
    vmovupd 32(%rsi,%rax,8), %ymm6
    vmulpd  0(%rdx,%rax,8),  %ymm5, %ymm5
    vmulpd  32(%rdx,%rax,8), %ymm6, %ymm6
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    addq    $8, %rax

.Ltail4:
    movq    %rcx, %r9
    subq    %rax, %r9
    cmpq    $4, %r9
    jb      .Lreduce
    vmovupd 0(%rsi,%rax,8), %ymm5
    vmulpd  0(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %rax

.Lreduce:
    # combine the four accumulators
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0

    # ---- scalar remainder (0..3 elements) ----
    cmpq    %rcx, %rax
    jae     .Lend
.Lscalar:
    vmovsd  0(%rsi,%rax,8), %xmm1
    vmulsd  0(%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rcx, %rax
    jb      .Lscalar

.Lend:
    vzeroupper
.Ldone:
    ret
    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
