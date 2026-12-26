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
    #   R8   : end pointer (x + 8*n), exclusive bound for the scalar tail
    #   RCX  : loop counter for the vector loop (number of 4-double blocks)
    #   YMM0 : vector accumulator 0 (squares)
    #   YMM1 : vector accumulator 1 (squares)
    #   YMM2 : scratch (vector load / square)
    #   XMM2 : scratch (scalar load / square)
    #   XMM3 : scalar accumulator for the tail
    #   XMM0 : final result (SysV: double return value in xmm0)

    vpxor   %ymm0, %ymm0, %ymm0    # zero vector accumulators
    vpxor   %ymm1, %ymm1, %ymm1

    # R8 = x + 8*n  (byte address one past the last element)
    # RCX = floor(n / 4): number of full 4-double blocks
    leaq    (%rsi,%rdi,8), %r8
    movq    %rdi, %rcx
    shrq    $2, %rcx

    # Vector loop: each iteration handles exactly one 32-byte block,
    # so every load is within the floor(n/4)*32 leading bytes of x.
    testq   %rcx, %rcx
    jz      .Ltail
.Lloop:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lloop

.Ltail:
    # Scalar tail: exactly (n mod 4) elements remain, from RSI to R8.
    # By construction RSI = x + 8*4*floor(n/4), R8 = x + 8*n, so the
    # loop runs exactly n mod 4 times (0..3) and never over-reads.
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
    # Combine the two vector accumulators and reduce 4 doubles to one.
    vaddpd  %ymm1, %ymm0, %ymm0    # YMM0 = sum of both accumulators
    vextractf128 $1, %ymm0, %xmm1  # XMM1 = high two lane sums
    vaddpd  %xmm1, %xmm0, %xmm0    # XMM0 = [lanes 0+2, lanes 1+3]
    vhaddpd %xmm0, %xmm0, %xmm0    # both lanes hold the 4-way total
    vaddsd  %xmm3, %xmm0, %xmm0    # add scalar tail squares
    vsqrtsd %xmm0, %xmm0, %xmm0    # sqrt of the total

    vzeroupper
    ret
