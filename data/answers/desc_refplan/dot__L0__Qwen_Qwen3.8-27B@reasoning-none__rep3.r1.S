    .text
    .globl dot
    .type dot, @function

dot:
    # System V: rdi = n, rsi = x, rdx = y
    # Return: xmm0

    movq    %rsi, %r8           # r8 = x
    movq    %rdx, %r9           # r9 = y
    movq    %rdi, %r10          # r10 = n

    # Compute scalar_start = n & -4
    movq    %r10, %r13
    andq    $-4, %r13           # r13 = n & -4

    # Number of vector groups (each group = 4 doubles)
    movq    %r13, %rax
    shrq    $2, %rax            # rax = number of 4-element groups

    # Clear vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop
    testq   %rax, %rax
    jle     .Lscalar_only

    movq    %r8, %r11           # r11 = x pointer
    movq    %r9, %r12           # r12 = y pointer

    .Lvec_loop:
        vmovupd (%r11), %ymm1       # Load 4 doubles from x
        vmovupd (%r12), %ymm2       # Load 4 doubles from y
        vmulpd  %ymm2, %ymm1, %ymm1 # Multiply element-wise
        vaddpd  %ymm1, %ymm0, %ymm0 # Accumulate
        addq    $32, %r11
        addq    $32, %r12
        decq    %rax
        jne     .Lvec_loop

    # Reduce ymm0 to scalar in xmm0
    # ymm0 = [s0, s1, s2, s3]
    # Add upper 128 bits to lower 128 bits
    vextracti128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    vaddpd    %xmm1, %xmm0, %xmm0   # xmm0 = [s0+s2, s1+s3]
    # Now add the two lanes
    vshufpd   $1, %xmm0, %xmm0, %xmm1  # xmm1 = [s1+s3, s0+s2]
    vaddsd    %xmm1, %xmm0, %xmm0      # xmm0 = (s0+s2) + (s1+s3)

.Lscalar_only:
    # Scalar tail from index r13 to n-1
    cmpq    %r10, %r13
    je      .Ldone

    leaq    0(%r8, %r13, 8), %r11   # r11 = x + r13*8
    leaq    0(%r9, %r13, 8), %r12   # r12 = y + r13*8

    .Lscalar_loop:
        vmovsd  (%r11), %xmm1        # Load x[i]
        vmulsd  (%r12), %xmm1, %xmm1 # Multiply by y[i]
        vaddsd  %xmm1, %xmm0, %xmm0  # Accumulate
        addq    $8, %r11
        addq    $8, %r12
        addq    $1, %r13
        cmpq    %r10, %r13
        jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
