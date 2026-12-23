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

    /* Vectorized loop with AVX2 (YMM registers, 4 doubles per iteration) */
    vxorpd  %ymm0, %ymm0, %ymm0        # Accumulator (sum of squares)

    cmpq    $4, %rdi
    jl      .L_scalar_loop             # If n < 4, go to scalar

    /* Main vector loop: process 4 doubles per iteration */
    movq    %rdi, %rax                 # Copy n
    andq    $-4, %rax                  # Round down to multiple of 4
    jz      .L_scalar_loop             # Should not happen since n >= 4

    leaq    (%rsi,%rax,8), %rdx        # End pointer for vector loop

.L_vector_loop:
    vmovupd (%rsi), %ymm1              # Load 4 doubles
    vmulpd  %ymm1, %ymm1, %ymm1        # Square them
    vaddpd  %ymm1, %ymm0, %ymm0        # Accumulate
    addq    $32, %rsi                  # Advance by 4 doubles (32 bytes)
    cmpq    %rdx, %rsi
    jne     .L_vector_loop

    /* Scalar remainder (0-3 elements) */
    subq    %rax, %rdi                 # n -= processed_count
    jz      .L_hadd                    # If no remainder, go to horizontal add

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

    /* Add scalar remainder (in xmm1) to vector accumulator (ymm0) 
     * using a 256-bit add to avoid zeroing upper lanes of ymm0. */
    vxorpd  %ymm1, %ymm1, %ymm1        # Zero ymm1
    vmovsd  %xmm1, %xmm1, %xmm1        # ymm1 = [scalar_sum, 0, 0, 0] (xmm write zero-extends to ymm)
    vaddpd  %ymm1, %ymm0, %ymm0        # Add to vector accumulator

    /* Horizontal add of YMM0 (4 doubles) -> XMM0 */
.L_hadd:
    /* Extract high 128 bits (elements 2,3) and add to low 128 bits (elements 0,1) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0        # xmm0[0]+=xmm0[2], xmm0[1]+=xmm0[3]

    /* Horizontal add the two doubles in xmm0 */
    vhaddpd %xmm0, %xmm0, %xmm0        # xmm0[0] = xmm0[0]+xmm0[1]

    /* Square root */
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.L_return_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
