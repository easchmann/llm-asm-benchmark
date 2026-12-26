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

    /* Vector accumulator (YMM0) and scalar accumulator (XMM1) */
    vxorpd  %ymm0, %ymm0, %ymm0        # Zero vector accumulator
    vxorpd  %xmm1, %xmm1, %xmm1        # Zero scalar accumulator

    /* Check if we have at least 4 elements for vector loop */
    cmpq    $4, %rdi
    jl      .L_scalar_loop             # If n < 4, skip to scalar

    /* Main vector loop: process 4 doubles per iteration (AVX2) */
    movq    %rdi, %rax                 # Copy n
    andq    $-4, %rax                  # Round down to multiple of 4
    leaq    (%rsi,%rax,8), %rdx        # End pointer for vector loop

.L_vector_loop:
    vmovupd (%rsi), %ymm2              # Load 4 doubles
    vmulpd  %ymm2, %ymm2, %ymm2        # Square them
    vaddpd  %ymm2, %ymm0, %ymm0        # Accumulate into ymm0
    addq    $32, %rsi                  # Advance pointer by 4 doubles (32 bytes)
    cmpq    %rdx, %rsi
    jne     .L_vector_loop

    /* Calculate remaining elements (0-3) */
    subq    %rax, %rdi                 # n -= processed_count

.L_scalar_loop:
    testq   %rdi, %rdi
    jz      .L_reduce_vector           # No scalar remainder

.L_scalar_loop_body:
    vmovsd  (%rsi), %xmm2              # Load one double
    vmulsd  %xmm2, %xmm2, %xmm2        # Square it
    vaddsd  %xmm2, %xmm1, %xmm1        # Accumulate into xmm1 (scalar sum)
    addq    $8, %rsi
    decq    %rdi
    jnz     .L_scalar_loop_body

.L_reduce_vector:
    /* Horizontal reduction of YMM0 (4 lanes) -> XMM0 (1 lane) */
    vextractf128 $1, %ymm0, %xmm2      # Extract high 128 bits (lanes 2,3) to xmm2
    vaddpd  %xmm2, %xmm0, %xmm0        # Add to low 128 bits (lanes 0,1) -> xmm0 = [l0+l2, l1+l3]
    vhaddpd %xmm0, %xmm0, %xmm0        # Horizontal add -> xmm0 = [sum_vec, sum_vec]

    /* Add scalar remainder (in xmm1) to vector sum (in xmm0) */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Square root and return */
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.L_return_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
