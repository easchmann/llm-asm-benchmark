/* 
 * nrm2: compute the Euclidean norm (L2 norm) of a vector.
 * 
 * Input:
 *   rdi = n (long, number of elements)
 *   rsi = x (const double*, pointer to vector)
 *
 * Output:
 *   xmm0 = sqrt(sum(x[i]^2))
 *
 * This implementation uses a simple loop that accumulates the sum of squares
 * and then takes the square root at the end. It uses SSE2/AVX instructions
 * for 4-way vectorized accumulation. For simplicity and robustness, we handle
 * the tail elements (n % 4) scalar-wise.
 */
    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Prologue: no need to save registers that are callee-saved
    # because we don't modify them.

    # xmm0 will hold the accumulator sum of squares.
    # We initially set it to zero.
    xorpd %xmm0, %xmm0

    # Check if n >= 4, otherwise skip vectorized loop.
    cmpq $4, %rdi
    jl .L_scalar_loop

    # Vectorized loop: process 4 elements at a time using AVX/SSE.
    # We'll use YMM registers to hold 4 doubles.
    # We need to round down n to a multiple of 4 for the vector part.
    movq %rdi, %rcx          # rcx = n (working copy)
    andq $-4, %rcx           # rcx = n & ~3  (largest multiple of 4 <= n)
    # vxorpd on YMM0 to zero
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0

.L_vector_loop:
    # Load 4 doubles from x[i:i+3]
    vmovupd (%rsi), %ymm1
    # Multiply by itself (square)
    vmulpd %ymm1, %ymm1, %ymm1   # ymm1 = x[i]^2, x[i+1]^2, x[i+2]^2, x[i+3]^2
    # Add to accumulator
    vaddpd %ymm1, %ymm0, %ymm0   # ymm0 += ymm1

    # Advance pointer and counter
    addq $32, %rsi              # 4 doubles = 32 bytes
    subq $4, %rcx
    jnz .L_vector_loop

    # Horizontal sum of YMM0 (4 doubles) into XMM0
    vhaddpd %ymm0, %ymm0, %ymm1  # ymm1[0] = ymm0[0]+ymm0[1], ymm1[1]=ymm0[2]+ymm0[3], ...
    vperm2f128 $1, %ymm1, %ymm1, %ymm2  # ymm2 = upper 128 bits of ymm1
    vaddpd %ymm1, %ymm2, %ymm3   # ymm3[0] = ymm1[0]+ymm2[0], ymm3[1]=ymm1[1]+ymm2[1]
    # Now we need the lower 128-bit lane of ymm3, which contains the sum.
    vmovupd %ymm3, %xmm0        # xmm0 = low 128 bits of ymm3 (contains sum of 4)

    # Now we need to add the scalar tail elements.
    # rdi - rcx'? We have used rcx as a copy; better to recompute remaining.
    # We saved original n in rdi, but we modified rsi and rdi? Actually we modified rsi, but rdi still = n.
    # Remaining elements = n - (n & ~3) = n % 4.
    movq %rdi, %rax
    andq $3, %rax               # rax = n % 4
    testq %rax, %rax
    jz .L_done                  # if no tail, jump to sqrt

.L_scalar_loop:
    # At this point, either we entered directly (n<4) or we have tail elements.
    # We process remaining elements one by one.
.L_scalar_loop_start:
    movsd (%rsi), %xmm1         # load one double
    mulsd %xmm1, %xmm1          # square it
    addsd %xmm1, %xmm0          # accumulate in xmm0 (which already holds partial sum from vector part)
    addq $8, %rsi
    decq %rax
    jnz .L_scalar_loop_start

.L_done:
    # Compute square root
    sqrtsd %xmm0, %xmm0
    # Zero upper parts? Not needed. Result is in xmm0.
    # Return
    ret

.size nrm2, .-nrm2
