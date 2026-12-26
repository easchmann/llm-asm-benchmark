/*
 * Euclidean norm (L2-norm) of a double-precision vector.
 * double nrm2(long n, const double *x);
 *
 * System V AMD64 ABI:
 *   n  in %rdi
 *   x  in %rsi
 *   return value in %xmm0
 *
 * Uses AVX2 (256-bit YMM registers) with a scalar tail.
 */
.section .text
.align 16
.globl nrm2
.type nrm2,@function
nrm2:
    /*--------------------------------------------------------------
     * Register usage:
     *   %rdi = n (remaining element count)
     *   %rsi = x (pointer, advances)
     *   %ymm0, %ymm1, %ymm2, %ymm3 = partial sums (4 accumulators)
     *   %ymm4 = zero constant (for blending / unpacking)
     *--------------------------------------------------------------*/

    vxorpd   %ymm0, %ymm0, %ymm0        # sum0 = 0
    vxorpd   %ymm1, %ymm1, %ymm1        # sum1 = 0
    vxorpd   %ymm2, %ymm2, %ymm2        # sum2 = 0
    vxorpd   %ymm3, %ymm3, %ymm3        # sum3 = 0
    vxorpd   %ymm4, %ymm4, %ymm4        # zero vector

    cmpq     $32, %rdi
    jl       .L_tail_entry              # n < 32 → scalar only

    /*--------------------------------------------------------------
     * Align pointer to 32-byte boundary.
     * Process up to 3 elements (24 bytes) with scalar code.
     *--------------------------------------------------------------*/
    movq     %rsi, %rax
    andq     $31, %rax                  # misalignment in bytes
    je       .L_aligned                 # already aligned

    /* misaligned: process 1..3 elements until aligned */
    shrq     $3, %rax                   # misaligned doubles (0..3)
    subq     %rax, %rdi                 # decrease remaining count
.L_align_loop:
    testq    %rax, %rax
    je       .L_aligned
    vmovsd   (%rsi), %xmm5
    vmulsd   %xmm5, %xmm5, %xmm5
    vaddsd   %xmm5, %xmm0, %xmm0        # accumulate in low lane of ymm0
    addq     $8, %rsi
    decq     %rax
    jmp      .L_align_loop

.align 16
.L_aligned:
    /*--------------------------------------------------------------
     * Main vector loop: 32 elements (4 YMM registers) per iteration.
     *--------------------------------------------------------------*/
    cmpq     $32, %rdi
    jl       .L_vector_tail

.L_vector_loop:
    vmovapd  (%rsi), %ymm5
    vmovapd  32(%rsi), %ymm6
    vmovapd  64(%rsi), %ymm7
    vmovapd  96(%rsi), %ymm8

    vmulpd   %ymm5, %ymm5, %ymm5
    vmulpd   %ymm6, %ymm6, %ymm6
    vmulpd   %ymm7, %ymm7, %ymm7
    vmulpd   %ymm8, %ymm8, %ymm8

    vaddpd   %ymm5, %ymm0, %ymm0
    vaddpd   %ymm6, %ymm1, %ymm1
    vaddpd   %ymm7, %ymm2, %ymm2
    vaddpd   %ymm8, %ymm3, %ymm3

    addq     $32, %rsi
    subq     $32, %rdi
    cmpq     $32, %rdi
    jge      .L_vector_loop

    /*--------------------------------------------------------------
     * Vector tail: 1..31 elements remaining.
     * Process as many full 4-element vectors (YMM) as possible.
     *--------------------------------------------------------------*/
.L_vector_tail:
    cmpq     $4, %rdi
    jl       .L_scalar_tail

.L_vector_tail_loop:
    vmovupd  (%rsi), %ymm5              # Use unaligned load for tail
    vmulpd   %ymm5, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm0, %ymm0
    addq     $32, %rsi
    subq     $4, %rdi
    cmpq     $4, %rdi
    jge      .L_vector_tail_loop

    /*--------------------------------------------------------------
     * Scalar tail: 0..3 elements.
     *--------------------------------------------------------------*/
.L_scalar_tail:
    testq    %rdi, %rdi
    je       .L_reduce

.L_scalar_loop:
    vmovsd   (%rsi), %xmm5
    vmulsd   %xmm5, %xmm5, %xmm5
    vaddsd   %xmm5, %xmm0, %xmm0
    addq     $8, %rsi
    decq     %rdi
    jne      .L_scalar_loop

    /*--------------------------------------------------------------
     * Final reduction: sum four YMM accumulators → scalar double.
     *--------------------------------------------------------------*/
.L_reduce:
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vaddpd   %ymm3, %ymm0, %ymm0

    /* horizontal add within ymm0 */
    vextractf128 $1, %ymm0, %xmm1       # high 128 bits
    vaddpd   %xmm1, %xmm0, %xmm0        # add high to low
    vhaddpd  %xmm0, %xmm0, %xmm0        # hadd low 128
    vhaddpd  %xmm0, %xmm0, %xmm0        # hadd again → sum in low qword

    vsqrtsd  %xmm0, %xmm0, %xmm0        # sqrt (scalar double)
    vzeroupper                          # clean upper YMM state
    ret

/*--------------------------------------------------------------
 * Entry point for tiny n (n < 32): pure scalar.
 *--------------------------------------------------------------*/
.L_tail_entry:
    vxorpd   %xmm0, %xmm0, %xmm0        # sum = 0
    testq    %rdi, %rdi
    je       .L_reduce                  # n == 0 (should not happen per spec)
.L_tail_loop:
    vmovsd   (%rsi), %xmm1
    vmulsd   %xmm1, %xmm1, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    addq     $8, %rsi
    decq     %rdi
    jne      .L_tail_loop
    vsqrtsd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
