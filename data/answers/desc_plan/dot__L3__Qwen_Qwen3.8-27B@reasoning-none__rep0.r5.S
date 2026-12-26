/*
 * dot(n, x, y) - compute dot product of two double arrays
 * System V AMD64 ABI, x86-64 Linux
 *
 * Arguments:
 *   %rdi = n (number of elements)
 *   %rsi = pointer to x
 *   %rdx = pointer to y
 * Return:
 *   %xmm0 = sum of x[i]*y[i]
 */

    .globl dot
    .type dot, @function

dot:
    # %rdi = n, %rsi = x, %rdx = y

    # Save original pointers in caller-saved registers
    movq %rsi, %r9        # %r9 = x pointer
    movq %rdx, %r11       # %r11 = y pointer

    # Compute tail = n % 4
    movq %rdi, %r10
    andq $3, %r10         # %r10 = n % 4

    # Compute vector iterations = (n - tail) / 4
    movq %rdi, %r8
    subq %r10, %r8        # %r8 = n - tail
    shrq $2, %r8          # %r8 = number of vector iterations

    # Initialize vector accumulator YMM3 to zero
    vxorpd %ymm3, %ymm3, %ymm3    # YMM3 = 0

    # Vector loop: process 4 doubles at a time
    testq %r8, %r8
    jz .L_skip_vector

.L_vector_loop:
    # Load 4 doubles from x into YMM0
    vmovupd (%r9), %ymm0
    # Load 4 doubles from y into YMM2
    vmovupd (%r11), %ymm2
    # Multiply element-wise: YMM1 = YMM0 * YMM2
    vmulpd %ymm2, %ymm0, %ymm1
    # Accumulate: YMM3 += YMM1
    vaddpd %ymm1, %ymm3, %ymm3

    # Advance pointers by 32 bytes (4 doubles)
    addq $32, %r9
    addq $32, %r11
    # Decrement loop counter
    decq %r8
    jnz .L_vector_loop

.L_skip_vector:
    # Reduce YMM3 (4 partial sums) to a single scalar in XMM0
    # YMM3 = [s0, s1, s2, s3]

    # Extract low 128 bits (s0, s1) into XMM0
    vmovdqu %xmm3, %xmm0
    # Extract high 128 bits (s2, s3) into XMM1
    vextracti128 $1, %ymm3, %xmm1

    # Add them: XMM2 = XMM0 + XMM1 = [s0+s2, s1+s3]
    vaddpd %xmm1, %xmm0, %xmm2

    # Add the two doubles in XMM2: use shufpd to swap, then add
    shufpd $0x01, %xmm2, %xmm1   # XMM1 = [s1+s3, s0+s2]
    addpd %xmm1, %xmm2           # XMM2 = [total, total]

    # Take the low double into XMM0
    movsd %xmm2, %xmm0

    # Scalar tail loop: process remaining r10 elements (0 to 3)
    testq %r10, %r10
    jz .L_done

.L_scalar_loop:
    # Load x[i] into XMM1
    movsd (%r9), %xmm1
    # Load y[i] into XMM2
    movsd (%r11), %xmm2
    # Multiply: XMM1 = XMM1 * XMM2
    mulsd %xmm2, %xmm1
    # Add to accumulator: XMM0 += XMM1
    addsd %xmm1, %xmm0

    # Advance pointers by 8 bytes (1 double)
    addq $8, %r9
    addq $8, %r11
    # Decrement loop counter
    decq %r10
    jnz .L_scalar_loop

.L_done:
    # Result is in XMM0
    vzeroupper             # Clear AVX state as required by ABI
    ret

    .size dot, . - dot
