# double nrm2(long n, const double *x)
# Computes ||x||_2 = sqrt(sum_i x[i]^2) for a vector of length n (n >= 1).
# System V AMD64 ABI: n in %rdi, x in %rsi, result in %xmm0.
# Uses AVX (256-bit vector accumulation + scalar tail). No AVX-512, no calls.

    .text
    .globl nrm2
    .type   nrm2, @function
nrm2:
    # ymm1 = running sum of squares (4 doubles per vector)
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2     # just in case, keep ymm2 defined

.Lvec_loop:
    cmpq    $4, %rdi            # at least 4 elements left?
    jl      .Ltail
    vmovupd (%rsi), %ymm2       # load 4 doubles (unaligned-safe)
    vmulpd  %ymm2, %ymm2, %ymm2 # square them
    vaddpd  %ymm2, %ymm1, %ymm1 # acc += squares
    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .Lvec_loop

.Ltail:
    testq   %rdi, %rdi
    jz      .Lreduce
.Ltail_loop:
    vmovsd  (%rsi), %xmm2         # load one double
    vmulsd  %xmm2, %xmm2, %xmm2   # square it
    vaddsd  %xmm2, %xmm1, %xmm1   # acc += square
    addq    $8, %rsi
    decq    %rdi
    jnz     .Ltail_loop

.Lreduce:
    # Horizontal sum: add high 128-bit lane into low lane
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1     # low: x0+x4, high: x1+x5
    # Add the high half of xmm1 into the low half
    movhlps %xmm1, %xmm0            # xmm0[63:0] = xmm1[127:64]
    vaddsd  %xmm0, %xmm1, %xmm1     # xmm1[63:0] = total sum of squares
    sqrtsd  %xmm1, %xmm0            # xmm0 = sqrt(total)
    vzeroupper
    ret
    .size   nrm2, .-nrm2
