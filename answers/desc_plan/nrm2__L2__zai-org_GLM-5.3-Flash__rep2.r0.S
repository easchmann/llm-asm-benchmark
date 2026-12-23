# double nrm2(long n, const double *x)
# Computes the Euclidean norm ||x||_2 = sqrt(sum_{i=0}^{n-1} x[i]^2).
# GNU assembler, AT&T syntax, x86-64 System V, uses AVX (no AVX-512, no FMA3).

    .text
    .globl nrm2
    .align 16
nrm2:
    # On entry: RDI = n, RSI = x. Both caller-saved; no stack frame needed.
    #
    # Register assignment:
    #   RSI  : running pointer into x
    #   R8   : end pointer (x + 8*n), bound for the scalar tail
    #   RCX  : loop counter for the vector loop (number of 4-double blocks)
    #   YMM0 : vector accumulator 0 (squares)
    #   YMM1 : vector accumulator 1 (squares)
    #   XMM2 : scratch (scalar load / square)
    #   XMM3 : scalar accumulator for the tail
    #   XMM0 : final result (SysV: double return value)

    # Zero the accumulators.
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

    # R8 = x + 8*n  (one past the last element, byte address)
    movq    %rsi, %r8
    movq    %rdi, %rcx
    shlq    $3, %r8
    addq    %rsi, %r8

    # RCX = floor(n / 4): number of full 4-double blocks
    shrq    $2, %rcx

    testq   %rcx, %rcx
    jz      .Ltail

    # If the number of blocks is odd, peel one block into YMM0 so the
    # remaining count is even for the 2x-unrolled loop.
    testb   $1, %cl
    jz      .Lloop
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    subq    $1, %rcx

.Lloop:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rsi
    subq    $2, %rcx
    jnz     .Lloop

.Ltail:
    # Scalar tail: exactly (n mod 4) elements remain. RSI points at the
    # first remaining element; R8 = x + 8*n is the exclusive end, so the
    # loop runs exactly RSI < R8, i.e. n mod 4 times.
    vxorps  %xmm3, %xmm3, %xmm3
    cmpq    %r8, %rsi
    jae     .Lreduce
.Ltailloop:
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm3
    addq    $8, %rsi
    cmpq    %r8, %rsi
    jb      .Ltailloop

.Lreduce:
    # Combine the two vector accumulators and reduce 4 doubles to one:
    #   YMM0 = [a0+b0, a1+b1, a2+b2, a3+b3]
    vaddpd  %ymm1, %ymm0, %ymm0
    #   XMM1 = [a2+b2, a3+b3] (high 128 bits), XMM0 (low) = [a0+b0, a1+b1]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    #   Horizontal add: lane 0 = lane0 + lane1 = sum of all 4 lane sums.
    #   (A single vhaddpd collapses the pair; both result lanes hold the
    #   total, lane 0 is the one we use.)
    vhaddpd %xmm0, %xmm0, %xmm0
    #   Add the scalar tail's squares and take the square root.
    vaddsd  %xmm3, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret
