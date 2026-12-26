    .file   "dot.s"
    .text
    .globl  dot
    .type   dot, @function

dot:
    # System V: rdi = n, rsi = x, rdx = y
    # Return value in xmm0 (double)

    # rax = n & -4 (number of elements to process in vector part)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Clear vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles at a time
    # We use 0-based index in rax (element count), so we iterate while rax > 0
    # Actually, let's use a different approach: use r12 as counter of remaining elements
    movq    %rax, %r12          # r12 = number of elements to process in vector part

    # If r12 is 0, skip the vector loop
    testq   %r12, %r12
    je      L_vector_done

L_vector_loop:
    # Load 4 doubles from x
    vmovupd 0(%rsi), %ymm1
    # Load 4 doubles from y
    vmulpd  0(%rdx), %ymm1
    # Add to accumulator
    vaddpd  %ymm1, %ymm0, %ymm0

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r12

    # Loop while r12 > 0
    testq   %r12, %r12
    jg      L_vector_loop

L_vector_done:
    # Reduce ymm0 to a scalar in the lower 128 bits
    # Add upper 128 bits to lower 128 bits
    vextracthi128 %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Now add the two remaining doubles in the lower 128 bits
    # Use shuffle to add the two lanes
    # Shuffle to get the two doubles in different positions
    # Actually, let's just add the two halves:
    # We have [a0, a1, a2, a3] -> after extract+add we have [a0+a2, a1+a3, ?, ?]
    # Wait, that's not quite right. Let me think again.
    # 
    # ymm0 = [a0, a1, a2, a3] (lane 0, lane 1, lane 2, lane 3)
    # vextracthi128 gives us the upper 128 bits: [a2, a3]
    # vaddpd adds element-wise: [a0+a2, a1+a3, ?, ?]
    # Now we need to add (a0+a2) + (a1+a3)
    # Use vshufpd to swap the two halves
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # xmm0 now holds the sum of the vector part

    # Scalar loop for remaining elements
    # rdi still holds n, rsi and rdx have been advanced by 4*(r12_initial/4) doubles
    # But wait, rsi and rdx were modified. Let me reconsider.
    # 
    # Actually, rsi was the original x pointer, and we added 32 bytes per iteration.
    # After the vector loop, rsi = original_x + 32*(n&-4)/4 = original_x + 8*(n&-4)
    # And rdx = original_y + 8*(n&-4)
    # The remaining count is n - (n&-4)
    movq    %rdi, %r12
    subq    %rax, %r12          # r12 = n - (n & -4) = remainder

    # Scalar loop
    testq   %r12, %r12
    je      L_scalar_done

L_scalar_loop:
    # Load x[i]
    vmovsd  0(%rsi), %xmm1
    # Multiply by y[i]
    vmulsd  0(%rdx), %xmm1
    # Add to accumulator
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %r12

    testq   %r12, %r12
    jg      L_scalar_loop

L_scalar_done:
    vzeroupper
    ret
    .size   dot, .-dot
