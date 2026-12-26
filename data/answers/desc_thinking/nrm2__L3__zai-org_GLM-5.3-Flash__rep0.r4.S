# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]^2) for i in [0, n).
# AT&T syntax, System V AMD64 ABI, SSE2/AVX/AVX2 only (no AVX-512).
#
# Bug fixed from previous version: the main loop used ymm6 (i.e. its
# low 128 bits xmm6) as a scratch register, which clobbered the scalar
# tail accumulator that also lived in xmm6.  The loop scratch now uses
# ymm8 (unused under the SysV ABI, where all vector registers are
# caller-saved/volatile), leaving xmm6 solely for the tail.

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # %rdi = n, %rsi = x
    vxorpd  %ymm0, %ymm0, %ymm0        # accumulator lanes 0-3
    vxorpd  %ymm1, %ymm1, %ymm1        # accumulator lanes 4-7
    vxorpd  %ymm2, %ymm2, %ymm2        # accumulator lanes 8-11
    vxorpd  %ymm3, %ymm3, %ymm3        # accumulator lanes 12-15
    vxorpd  %xmm6, %xmm6, %xmm6        # scalar tail accumulator (private)

    # number of elements processed by the vector loop: n & ~15
    movq    %rdi, %rax
    andq    $-16, %rax
    testq   %rax, %rax
    jz      .Ltail

.Lmain_loop:
    vmovupd 0(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm8
    vmulpd  %ymm8, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm7
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi
    subq    $16, %rax
    jnz     .Lmain_loop

.Ltail:
    # remaining elements: n mod 16 (0..15), scalar accumulate into xmm6.
    # %rsi already points past the vectorized portion.
    movq    %rdi, %rax
    andq    $15, %rax
    testq   %rax, %rax
    jz      .Lreduce
.Ltail_loop:
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6
    addq    $8, %rsi
    subq    $1, %rax
    jnz     .Ltail_loop

.Lreduce:
    # vertical reduction of the four 4-lane accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # horizontal reduction down to a single double in lane 0
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = high pair of lanes
    vaddpd  %xmm1, %xmm0, %xmm0          # xmm0 = [s0+s2, s1+s3]
    vunpckhpd %xmm0, %xmm0, %xmm1        # xmm1 lane0 = s1+s3
    vaddsd  %xmm1, %xmm0, %xmm0          # xmm0 lane0 = vector part total

    # fold in the scalar tail
    vaddsd  %xmm6, %xmm0, %xmm0

    # sqrt(total)
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret
    .size   nrm2, .-nrm2
```
