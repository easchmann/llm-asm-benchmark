# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
# AVX (256-bit), no AVX-512, no FMA (separate mul/add).

    .text
    .globl dot
    .type  dot, @function
dot:
    # rax = n & -4   (multiple-of-4 count for the vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    # ymm0 = 0.0 (vector accumulator, four partial sums)
    vxorpd  %ymm0, %ymm0, %ymm0

    # ---- vector loop: i = 0,4,8,... while i < (n & -4) ----
    xorq    %rcx, %rcx              # rcx = i (element index)
.Lvec:
    cmpq    %rax, %rcx
    jae     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1   # x[i..i+3] (unaligned OK)
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lvec

    # ---- reduce the four lanes to a scalar in xmm0 ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = lanes 2,3
    vaddpd  %xmm1, %xmm0, %xmm1     # xmm1 = [s0+s2, s1+s3]
    vhaddpd %xmm1, %xmm1, %xmm0     # xmm0 = [s0+s1+s2+s3, ...] (duplicated)

    # ---- scalar loop: handle the remaining n mod 4 elements ----
.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper                      # clear upper YMM bits; xmm0 preserved
    ret

    .size dot, .-dot
