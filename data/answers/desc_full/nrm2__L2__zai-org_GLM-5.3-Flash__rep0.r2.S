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
    # Horizontal sum of all 4 lanes of ymm1 = {a0,a1,a2,a3,a4,a5,a6,a7}
    vextractf128 $1, %ymm1, %xmm2       # xmm2 = {a4,a5,a6,a7}
    vaddpd  %xmm2, %xmm1, %xmm1         # xmm1 = {a0+a4, a1+a5, a2+a6, a3+a7}
    movhlps %xmm1, %xmm3                # xmm3[63:0] = a2+a6
    vaddsd  %xmm3, %xmm1, %xmm1         # xmm1[63:0] = (a0+a4)+(a2+a6)
    vpermilpd $1, %xmm1, %xmm2          # xmm2[63:0] = a1+a5
    vaddsd  %xmm2, %xmm1, %xmm1         # xmm1[63:0] = (a0+a4)+(a2+a6)+(a1+a5)
    vmovhlps %xmm1, %xmm3               # xmm3[63:0] = a3+a7
    vaddsd  %xmm3, %xmm1, %xmm1         # full: all 8 lanes summed
    sqrtsd  %xmm1, %xmm0                # xmm0 = sqrt(total)
    vzeroupper
    ret
    .size   nrm2, .-nrm2
