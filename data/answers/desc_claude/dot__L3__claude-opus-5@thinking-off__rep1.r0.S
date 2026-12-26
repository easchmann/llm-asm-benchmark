    .text
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
dot:
    vxorpd  %xmm0, %xmm0, %xmm0          # accumulator (scalar / low lane)
    testq   %rdi, %rdi
    jle     .Ldone

    # ---- AVX2 path: 4 accumulators of 4 doubles = 16 doubles per iteration ----
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovapd %ymm1, %ymm2
    vmovapd %ymm1, %ymm3
    vmovapd %ymm1, %ymm4
    vmovapd %ymm1, %ymm1

    xorq    %rcx, %rcx                   # index i = 0

    movq    %rdi, %rax
    andq    $-16, %rax                   # count of elements handled by 16-wide loop
    jz      .Lafter16

.Lloop16:
    vmovupd 0(%rsi,%rcx,8), %ymm5
    vmovupd 32(%rsi,%rcx,8), %ymm6
    vmovupd 64(%rsi,%rcx,8), %ymm7
    vmovupd 96(%rsi,%rcx,8), %ymm8
    vmovupd 0(%rdx,%rcx,8), %ymm9
    vmovupd 32(%rdx,%rcx,8), %ymm10
    vmovupd 64(%rdx,%rcx,8), %ymm11
    vmovupd 96(%rdx,%rcx,8), %ymm12
    vmulpd  %ymm9,  %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7
    vmulpd  %ymm12, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    addq    $16, %rcx
    cmpq    %rax, %rcx
    jb      .Lloop16

.Lafter16:
    # ---- 4-wide loop ----
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    movq    %rdi, %rax
    andq    $-4, %rax
    cmpq    %rax, %rcx
    jae     .Lafter4

.Lloop4:
    vmovupd 0(%rsi,%rcx,8), %ymm5
    vmovupd 0(%rdx,%rcx,8), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lloop4

.Lafter4:
    # ---- horizontal sum of ymm1 into xmm0 ----
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0

    # ---- scalar tail ----
    cmpq    %rdi, %rcx
    jae     .Ldone

.Lloop1:
    vmovsd  0(%rsi,%rcx,8), %xmm1
    vmulsd  0(%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop1

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
