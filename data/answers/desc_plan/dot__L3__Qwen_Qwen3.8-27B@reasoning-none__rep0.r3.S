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
    
    # Compute tail = n % 4
    movq %rdi, %r10
    andq $3, %r10          # %r10 = n % 4
    
    # Compute vector iterations = n / 4 (integer division)
    movq %rdi, %r8
    andq $-4, %r8          # %r8 = n - (n%4) = n_vec
    shrq $2, %r8           # %r8 = n_vec / 4 = number of vector iterations
    
    # Initialize vector accumulator YMM3 to zero
    vxorpd %ymm3, %ymm3, %ymm3    # YMM3 = 0
    
    # Vector loop: process 4 doubles at a time
    testq %r8, %r8
    jz 1f                  # If no vector iterations, skip
    
.L_vector_loop:
    # Load 4 doubles from x into YMM0
    vmovupd (%rsi), %ymm0
    # Load 4 doubles from y into YMM2
    vmovupd (%rdx), %ymm2
    # Multiply element-wise: YMM1 = YMM0 * YMM2
    vmulpd %ymm2, %ymm0, %ymm1
    # Accumulate: YMM3 += YMM1
    vaddpd %ymm1, %ymm3, %ymm3
    
    # Advance pointers by 32 bytes (4 doubles)
    addq $32, %rsi
    addq $32, %rdx
    # Decrement loop counter
    decq %r8
    jnz .L_vector_loop
1:
    # Reduce YMM3 (4 partial sums) to a single scalar in XMM0
    # YMM3 = [s0, s1, s2, s3] where these are accumulated partial sums
    
    # Extract low 128 bits (s0, s1) into XMM0
    vmovdqu %xmm3, %xmm0
    # Extract high 128 bits (s2, s3) into XMM1
    vextracti128 $1, %ymm3, %xmm1
    
    # Now XMM0 = [s0, s1], XMM1 = [s2, s3]
    # Add them: XMM2 = XMM0 + XMM1 = [s0+s2, s1+s3]
    vaddpd %xmm1, %xmm0, %xmm2
    
    # Add the two doubles in XMM2: low + high
    # Use horizontal addition via vpermilpd or shufpd + addpd
    # Method: use vshufpd to duplicate and add
    
    # Create a permutation to swap the two elements: [1, 0]
    # Then add: [a0+a1, a1+a0], take low element
    
    # Use vshufpd with imm8 = 0b01000000 = 0x44: 
    #   For 128-bit: selects from XMM2 high/low
    #   Actually for 2 double: we want [elem1, elem0] from [elem0, elem1]
    #   shufpd imm8=0x01: dest[0] = src[1], dest[1] = src[0]
    vshufpd $0x01, %xmm2, %xmm1   # XMM1 = [s1+s3, s0+s2]
    vaddpd %xmm1, %xmm2, %xmm2    # XMM2 = [s0+s2+s1+s3, s1+s3+s0+s2]
    
    # Now both elements of XMM2 contain the total sum.
    # Move to XMM0: just take the low double
    movlpd %xmm2, %xmm0
    
    # Scalar tail loop: process remaining r10 elements (0 to 3)
    testq %r10, %r10
    jz 2f                  # If no tail elements, skip
    
.L_scalar_loop:
    # Load x[i] into XMM1
    movsd (%rsi), %xmm1
    # Load y[i] into XMM2
    movsd (%rdx), %xmm2
    # Multiply: XMM1 = XMM1 * XMM2
    mulsd %xmm2, %xmm1
    # Add to accumulator: XMM0 += XMM1
    addsd %xmm1, %xmm0
    
    # Advance pointers by 8 bytes (1 double)
    addq $8, %rsi
    addq $8, %rdx
    # Decrement loop counter
    decq %r10
    jnz .L_scalar_loop
2:
    # Result is in XMM0
    vzeroupper             # Clear AVX state as required by ABI
    ret

    .size dot, . - dot
