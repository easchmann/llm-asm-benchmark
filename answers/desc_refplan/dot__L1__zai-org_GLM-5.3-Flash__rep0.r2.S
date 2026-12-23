# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0
    .text
    .p2align 4
    .globl  dot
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
    # fold the upper 128 bits of ymm0 into the lower 128 bits.
    # After this, xmm0 lane0 = p0 + p2, lane1 = p1 + p3.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # combine the two remaining lanes: lane0 = (p0+p2) + (p1+p3).
    # vaddsd only touches lane 0; the stale upper lanes are discarded,
    # so no partial sum is counted twice.
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    # handle the last n mod 4 elements one by one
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
