# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.

    .text
    .globl  dot
    .type   dot, @function
dot:
    # r8 = n (keep original count for the scalar tail)
    movq    %rdi, %r8
    # rax = n & -4  (number of elements handled by the vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    # ymm0 = 0.0 (four-lane accumulator)
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %ecx, %ecx          # i = 0

    jmp     .Lvec_check
.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm2        # x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm2, %ymm1 # x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0         # accumulate
    addq    $4, %rcx
.Lvec_check:
    cmpq    %rax, %rcx
    jb      .Lvec_loop

    # Reduce the four lanes down to a single lane in xmm0.
    # This is correct even if the vector loop never ran (sum of zeros = 0).
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0         # lanes 0+2, 1+3
    vhaddpd %xmm0, %xmm0, %xmm0         # low lane = total sum

    vzeroupper                          # clear upper YMM bits; xmm0 preserved

    # Scalar tail: i = rax's remainder elements, i < n
.Lscalar_loop:
    cmpq    %r8, %rcx
    jae     .Ldone
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    ret
    .size   dot, .-dot
