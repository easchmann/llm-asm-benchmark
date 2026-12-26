    .file   "dot.S"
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

    # r8 = number of elements to process in vector part
    movq    %rax, %r8

    # If r8 is 0, skip the vector loop
    testq   %r8, %r8
    je      L_vector_done

L_vector_loop:
    # Load 4 doubles from x
    vmovupd 0(%rsi), %ymm1
    # Multiply by 4 doubles from y
    vmulpd  0(%rdx), %ymm1, %ymm1
    # Add to accumulator
    vaddpd  %ymm1, %ymm0, %ymm0

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r8

    # Loop while r8 > 0
    testq   %r8, %r8
    jg      L_vector_loop

L_vector_done:
    # Reduce ymm0 to a scalar in the lower 128 bits
    # ymm0 = [a, b, c, d] (lane 0=a, lane 1=b, lane 2=c, lane 3=d)
    
    # Extract upper 128 bits (c, d) into xmm1
    vextractf128 $1, %ymm0, %xmm1
    # xmm0 = [a, b], xmm1 = [c, d]
    
    # Add: xmm0 = [a+c, b+d]
    vaddpd    %xmm1, %xmm0, %xmm0
    
    # Now we need to add the two doubles in xmm0
    # Use vpermilpd to swap: [b+d, a+c]
    vpermilpd $0x01, %xmm0, %xmm1
    # Add: xmm0 = [(a+c)+(b+d), (b+d)+(a+c)]
    vaddpd    %xmm1, %xmm0, %xmm0
    # The low 64 bits now contain the full sum

    # Scalar loop for remaining elements
    movq    %rdi, %r8
    subq    %rax, %r8          # r8 = n - (n & -4) = remainder

    testq   %r8, %r8
    je      L_scalar_done

L_scalar_loop:
    vmovsd  0(%rsi), %xmm1
    vmulsd  0(%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %r8

    testq   %r8, %r8
    jg      L_scalar_loop

L_scalar_done:
    vzeroupper
    ret
    .size   dot, .-dot
