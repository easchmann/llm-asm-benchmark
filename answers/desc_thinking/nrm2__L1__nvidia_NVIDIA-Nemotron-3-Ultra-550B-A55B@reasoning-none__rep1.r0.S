# nrm2.S - Euclidean norm of a double-precision vector
# double nrm2(long n, const double *x)
# Computes sqrt(sum(x[i]*x[i])) for i=0..n-1
# Uses AVX2 for 4x unrolled vectorized accumulation

.text
.align 16
.globl nrm2
.type nrm2, @function

nrm2:
    # Registers per System V AMD64 ABI:
    # RDI = n (long)
    # RSI = x (const double *)
    # XMM0 = return value (double)
    #
    # We'll use:
    # YMM0..YMM3 = 4 partial sums (4 doubles each)
    # YMM4 = broadcast 1.0 for horizontal add
    # RAX = loop counter
    # RCX = pointer

    testq   %rdi, %rdi          # n <= 0? (spec says n>=1, but be safe)
    jle     .Lreturn_zero

    vxorpd  %ymm0, %ymm0, %ymm0 # sum0 = 0
    vxorpd  %ymm1, %ymm1, %ymm1 # sum1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2 # sum2 = 0
    vxorpd  %ymm3, %ymm3, %ymm3 # sum3 = 0

    movq    %rdi, %rax          # rax = n
    movq    %rsi, %rcx          # rcx = x
    shrq    $4, %rax            # rax = n/4 (number of 4-element chunks)
    jz      .Lscalar_loop       # if n < 4, go to scalar

    .p2align 4
.Lvector_loop:
    vmovupd (%rcx), %ymm4       # load x[i..i+3]
    vmovupd 32(%rcx), %ymm5     # load x[i+4..i+7]
    vmovupd 64(%rcx), %ymm6     # load x[i+8..i+11]
    vmovupd 96(%rcx), %ymm7     # load x[i+12..i+15]

    vmulpd  %ymm4, %ymm4, %ymm4 # square
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0 # accumulate
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rcx          # advance pointer by 16 doubles = 128 bytes
    decq    %rax
    jnz     .Lvector_loop

    # Combine 4 partial sum vectors into one
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add high to low
    vperm2f128 $1, %ymm0, %ymm0, %ymm1  # swap 128-bit lanes (not needed, use hadd)
    # Better: haddpd twice
    vhaddpd %xmm0, %xmm0, %xmm0     # hadd: (a3+a2, a1+a0)
    vhaddpd %xmm0, %xmm0, %xmm0     # hadd: (sum, sum)
    # Now xmm0[0] = total sum

    # Remainder elements (n % 16)
    movq    %rdi, %rax
    andq    $15, %rax               # rax = n % 16
    jz      .Lsqrt

.Lscalar_loop:
    # rcx points to next element, rax = remaining count
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rcx
    decq    %rax
    jnz     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt(sum)
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
