# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0
    .text
    .globl dot
    .type   dot, @function
dot:
    # accumulator: ymm0 = four partial sums, cleared
    vxorpd  %ymm0, %ymm0, %ymm0

    # rax = n & -4   (number of elements handled by the vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    # rcx = i = 0
    xorl    %ecx, %ecx

.Lvec_loop:
    cmpq    %rax, %rcx
    jae     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lvec_loop

.Lreduce:
    # fold the upper 128 bits of ymm0 into the lower 128 bits
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # now xmm0 = {s0+s4, s1+s5, s2+s6, s3+s7}; fold high half of xmm0 into low half
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # now xmm0 = {s_lo, s_hi}; combine the two remaining lanes
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %ymm0   # keep ymm0 clean in the low lane

.Lscalar_loop:
    # handle the last n % 4 elements one by one
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.Lsize_dot:
    .size   dot, .Lsize_dot - dot
