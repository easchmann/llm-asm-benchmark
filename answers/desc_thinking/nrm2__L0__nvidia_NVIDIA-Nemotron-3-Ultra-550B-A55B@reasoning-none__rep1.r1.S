#include <immintrin.h>

.text
.globl nrm2
.type nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n
# rsi = x
# returns double in xmm0
nrm2:
    # Setup accumulators
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = sum vector 0
    vxorpd  %ymm1, %ymm1, %ymm1     # ymm1 = sum vector 1
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = sum vector 2
    vxorpd  %ymm3, %ymm3, %ymm3     # ymm3 = sum vector 3

    cmpq    $16, %rdi
    jl      .L_vector_tail          # if n < 16, skip main vector loop

.L_vector_loop:
    # Process 16 elements per iteration (4 ymm registers)
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi              # 16 * 8 = 128 bytes
    subq    $16, %rdi
    cmpq    $16, %rdi
    jge     .L_vector_loop

.L_vector_tail:
    # Process remaining 12, 8, or 4 elements (multiples of 4)
    cmpq    $12, %rdi
    jl      .L_tail_8
    # 12 elements
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    addq    $96, %rsi
    subq    $12, %rdi
    jmp     .L_scalar_loop

.L_tail_8:
    cmpq    $8, %rdi
    jl      .L_tail_4
    # 8 elements
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $64, %rsi
    subq    $8, %rdi
    jmp     .L_scalar_loop

.L_tail_4:
    cmpq    $4, %rdi
    jl      .L_scalar_loop
    # 4 elements
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    subq    $4, %rdi

.L_scalar_loop:
    # Scalar cleanup for remaining 0-3 elements
    testq   %rdi, %rdi
    jz      .L_reduce

    # rdi is 1, 2, or 3
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0     # add to low element of ymm0
    decq    %rdi
    jz      .L_reduce
    addq    $8, %rsi

    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    decq    %rdi
    jz      .L_reduce
    addq    $8, %rsi

    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

.L_reduce:
    # Horizontal sum of ymm0, ymm1, ymm2, ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Now ymm0 has 4 partial sums. Reduce to scalar.
    # Extract high 128 bits to xmm1
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [sum0+sum2, sum1+sum3]

    # Swap the two doubles in xmm0 and add low elements
    vpermilpd $0x1, %xmm0, %xmm1    # Swap doubles -> [sum1+sum3, sum0+sum2]
    vaddsd  %xmm1, %xmm0, %xmm0     # Add low element -> sum0+sum1+sum2+sum3 in low

    # sqrt
    vsqrtsd %xmm0, %xmm0, %xmm0

    ret

.size nrm2, .-nrm2
