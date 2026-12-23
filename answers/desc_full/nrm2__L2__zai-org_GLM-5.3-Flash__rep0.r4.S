# double nrm2(long n, const double *x)
# Computes ||x||_2 = sqrt(sum_i x[i]^2) for a vector of length n (n >= 1).
# System V AMD64 ABI: n in %rdi, x in %rsi, result returned in %xmm0.
# Uses AVX (256-bit vector accumulation + scalar tail). No AVX-512, no calls.

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # ymm1 = running sum of squares, one lane per element position (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1

.Lvec_loop:
    cmpq    $4, %rdi            # at least 4 elements left?
    jl      .Ltail
    vmovupd (%rsi), %ymm0       # load 4 doubles (unaligned-safe)
    vmulpd  %ymm0, %ymm0, %ymm0 # square them
    vaddpd  %ymm0, %ymm1, %ymm1 # acc += squares (lane-wise)
    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .Lvec_loop

.Ltail:
    testq   %rdi, %rdi          # any leftover elements (n % 4 != 0)?
    jz      .Lreduce
1:  vmovsd  (%rsi), %xmm0       # load one double
    vmulsd  %xmm0, %xmm0, %xmm0 # square it
    vaddsd  %xmm0, %xmm1, %xmm1 # acc += square
    addq    $8, %rsi
    subq    $1, %rdi
    jnz     1b

.Lreduce:
    # ymm1 holds {s0, s1, s2, s3}; sum all four lanes
    vextractf128 $1, %ymm1, %xmm2     # xmm2 = {s2, s3}
    vaddpd  %xmm2, %xmm1, %xmm1       # xmm1 = {s0+s2, s1+s3}
    vunpckhpd %xmm1, %xmm1, %xmm2     # xmm2 = {s1+s3, s1+s3}
    vaddsd  %xmm2, %xmm1, %xmm1       # xmm1 lane0 = (s0+s2) + (s1+s3)
    sqrtsd  %xmm1, %xmm0              # xmm0 = sqrt(total)
    vzeroupper                        # AFTER extraction: clear upper ymm halves
    ret

    .size   nrm2, .-nrm2
