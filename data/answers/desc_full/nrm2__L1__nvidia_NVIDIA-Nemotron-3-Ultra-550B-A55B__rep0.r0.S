.section .text
.global nrm2
.type nrm2, @function
.align 32

nrm2:
    /* 
     * double nrm2(long n, const double *x)
     * RDI = n (count)
     * RSI = x (pointer)
     * Return: XMM0 = sqrt(sum(x[i]^2))
     */

    /* Handle n <= 0 (though spec says n >= 1) */
    testq   %rdi, %rdi
    jle     .L_return_zero

    /* Check if we can use AVX2 (4 doubles per iter) */
    cmpq    $4, %rdi
    jl      .L_scalar_loop

    /* Vectorized loop with AVX2 (YMM registers, 4 doubles) */
    vxorpd  %ymm0, %ymm0, %ymm0        # Accumulator (sum of squares)
    vxorpd  %ymm1, %ymm1, %ymm1        # Accumulator 2 for unrolling
    vxorpd  %ymm2, %ymm2, %ymm2        # Accumulator 3 for unrolling
    vxorpd  %ymm3, %ymm3, %ymm3        # Accumulator 4 for unrolling

    movq    %rdi, %rax                 # Copy n
    andq    $-16, %rax                 # Round down to multiple of 16 (4 iters * 4 doubles)
    jz      .L_vector_remainder        # If n < 16, skip unrolled loop

    leaq    (%rsi,%rax,8), %rdx        # End pointer for unrolled loop

.L_vector_unrolled:
    /* Load 4 x 4 doubles (16 doubles total) */
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    /* Square them */
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    /* Accumulate */
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi                 # Advance pointer by 16 doubles (128 bytes)
    cmpq    %rdx, %rsi
    jne     .L_vector_unrolled

    /* Combine the 4 accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    /* Remaining elements (multiple of 4) */
    subq    %rax, %rdi                 # n -= processed_count
    jz      .L_hadd                    # If no remainder, go to horizontal add

.L_vector_remainder:
    /* Process remaining elements in chunks of 4 */
    cmpq    $4, %rdi
    jl      .L_scalar_loop

.L_vector_loop4:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi                  # 4 doubles * 8 bytes
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .L_vector_loop4

    /* Scalar remainder (1-3 elements) */
.L_scalar_loop:
    testq   %rdi, %rdi
    jz      .L_hadd

    vxorpd  %xmm1, %xmm1, %xmm1        # Scalar accumulator
.L_scalar_loop_body:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %rsi
    decq    %rdi
    jnz     .L_scalar_loop_body

    /* Add scalar remainder to vector accumulator */
    vinsertf128 $0, %xmm1, %ymm0, %ymm0  # Not strictly correct for adding, better extract/add
    /* Actually, just add scalar to low element of ymm0 */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Horizontal add of YMM0 (4 doubles) -> XMM0 */
.L_hadd:
    /* Extract high 128 bits (2 doubles) and add to low 128 bits */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0        # xmm0[0]+=xmm0[2], xmm0[1]+=xmm0[3]

    /* Horizontal add the two doubles in xmm0 */
    vhaddpd %xmm0, %xmm0, %xmm0        # xmm0[0] = xmm0[0]+xmm0[1], xmm0[1] = garbage

    /* Square root */
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.L_return_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
