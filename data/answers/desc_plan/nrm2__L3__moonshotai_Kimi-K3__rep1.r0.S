# nrm2 - Euclidean norm of a double-precision vector
#
# double nrm2(long n, const double *x)
#
# System V calling convention:
#   rdi = n   (number of elements, n >= 1)
#   rsi = x   (pointer to n doubles)
#   return value in xmm0
#
# Leaf function: no calls, no stack usage, no callee-saved registers touched.
# Uses AVX (256-bit, 4 doubles/vector), two independent accumulators to
# break the FP-add dependency chain. No AVX-512.

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator 1 = +0.0
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator 2 = +0.0

    movq    %rdi, %rcx
    shrq    $3, %rcx                # rcx = floor(n / 8): main-loop trip count
    movq    %rdi, %rdx
    andl    $7, %edx                # rdx = n mod 8: remainder count

    testq   %rcx, %rcx
    jz      .Lrem                   # fewer than 8 elements: skip main loop

    .p2align 4
.Lmain:                             # 8 elements (64 bytes) per iteration
    vmovupd (%rsi), %ymm2           # load elements 0..3
    vmulpd  %ymm2, %ymm2, %ymm2     # square them
    vaddpd  %ymm2, %ymm0, %ymm0     # accumulate into acc 1
    vmovupd 32(%rsi), %ymm3         # load elements 4..7
    vmulpd  %ymm3, %ymm3, %ymm3     # square them
    vaddpd  %ymm3, %ymm1, %ymm1     # accumulate into acc 2
    addq    $64, %rsi
    decq    %rcx
    jnz     .Lmain

.Lrem:
    testl   $4, %edx                # is (n mod 8) >= 4 ?
    jz      .Lreduce
    vmovupd (%rsi), %ymm2           # one more full 256-bit vector (4 doubles)
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi

.Lreduce:                           # horizontal reduction, all VEX-encoded
    vaddpd  %ymm1, %ymm0, %ymm0     # merge the two accumulators: 4 lanes
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # 2 partial sums in xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1   # high double of xmm0
    vaddsd  %xmm1, %xmm0, %xmm0     # scalar sum of all vector squares

    andl    $3, %edx                # scalar tail count = n mod 4 (0..3)
    testl   %edx, %edx
    jz      .Lsqrt

    .p2align 4
.Ltail:                             # remaining 0..3 elements, one double each
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    decl    %edx
    jnz     .Ltail

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0     # result = sqrt(sum of squares)
    vzeroupper                      # avoid AVX/SSE transition penalty in caller
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
