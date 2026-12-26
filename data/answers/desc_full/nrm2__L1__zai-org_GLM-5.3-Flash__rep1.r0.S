# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]^2) for i in [0, n).
# System V AMD64: n in %rdi, x in %rsi, result in %xmm0.
# Uses AVX (256-bit) with two accumulators; scalar tail; no FMA, no AVX-512.

    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # %rdi = n (>= 1), %rsi = x
    vpxor   %xmm0, %xmm0, %xmm0     # accumulator A (low two lanes, ymm0)
    vpxor   %xmm2, %xmm2, %xmm2     # accumulator B (high two lanes, ymm2)
    movq    %rdi, %rax              # remaining element count

    # Main vector loop: 8 doubles per iteration (2 x 4-lane vectors)
.Lvector:
    cmpq    $8, %rax
    jb      .Lafter_vector
    vmulpd  0(%rsi),  %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  32(%rsi), %ymm2, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    addq    $64, %rsi
    subq    $8, %rax
    jmp     .Lvector

.Lafter_vector:
    # Handle one leftover 4-element vector if present
    testq   $4, %rax
    je      .Lscalar
    vmulpd  0(%rsi), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    andq    $3, %rax

    # Scalar tail: 0..3 elements remain
    .p2align 4
.Lscalar:
    testq   %rax, %rax
    je      .Lreduce
.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rax
    jne     .Lscalar_loop

.Lreduce:
    # Horizontal sum of the four accumulated lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # lane0 = a0+a1, lane1 = a2+a3
    vhaddpd %xmm0, %xmm0, %xmm0     # lane0 = total sum of squares
    sqrtsd  %xmm0, %xmm0            # result = sqrt(s)
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
