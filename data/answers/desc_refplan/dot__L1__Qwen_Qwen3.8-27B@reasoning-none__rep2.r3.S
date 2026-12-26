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

    # r8 = number of elements to process in vector part (use r8 instead of r12)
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
    # ymm0 = [a, b, c, d]
    # Step 1: vpermilpd $0x01 -> [b, a, d, c]
    # Step 2: vaddpd -> [a+b, a+b, c+d, c+d]
    # Step 3: vextractf128 $1 -> xmm1 = [c+d, c+d], xmm0 = [a+b, a+b]
    # Step 4: vaddpd xmm1 into xmm0 -> [a+b+c+d, a+b+c+d]
    # The result is in the low 64 bits of xmm0

    vpermilpd $0x01, %ymm0, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    # ymm0 = [S, S, T, T] where S=a+b, T=c+d
    # Extract upper 128 bits into xmm1
    vextractf128 $1, %ymm0, %xmm1
    # Now xmm0 has [S, S], xmm1 has [T, T]
    vaddpd    %xmm1, %xmm0, %xmm0
    # xmm0 = [S+T, S+T]
    # The low 64 bits contain the correct scalar sum S+T
    # We don't need to further reduce since both lanes are identical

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
