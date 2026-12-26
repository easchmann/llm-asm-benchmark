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
    vmovapd (%xmm3), %xmm3    # YMM3 = 0 (SSE style, works on ymm via 3-operand if AVX, but use vxorpd with proper syntax)
    # Actually, use vxorpd with 3 operands:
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
    # Use paddsd (packed add double) to add [low] + [high]? No, paddsd adds element-wise.
    # We need: result = XMM2[0] + XMM2[1]
    # Use: addsd after extracting, or use paddsd with itself shifted?
    # Simplest: extract low and high doubles and addsd.
    # movhpd %xmm2, %xmm1   ; XMM1 = high 64 bits of XMM2 (s1+s3)
    # movlpd %xmm2, %xmm1   ; no, that would overwrite.
    
    # Better approach:
    # movlpd %xmm2, %xmm1   ; XMM1 = low double (s0+s2)
    # movhpd %xmm2, %xmm1   ; XMM1 = high double (s1+s3) -- this overwrites
    # So:
    # movlpd %xmm2, %xmm1
    # addsd: can't add to itself easily.
    
    # Let's use:
    # movlpd %xmm2, %xmm1   ; XMM1 = s0+s2
    # movhpd %xmm2, %xmm0   ; XMM0 = s1+s3
    # addsd %xmm0, %xmm1    ; XMM1 = (s0+s2) + (s1+s3)
    
    movlpd %xmm2, %xmm1
    movhpd %xmm2, %xmm0
    addsd  %xmm0, %xmm1     # XMM1 = total sum from vector part
    
    # Move to XMM0 for scalar tail addition
    movsd  %xmm1, %xmm0     # XMM0 = total
    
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
