    .text
    .globl dot
    .type dot, @function

dot:
    # System V calling convention:
    #   rdi = n
    #   rsi = x
    #   rdx = y
    # Return value in xmm0

    # Save n in rax, x pointer in r8, y pointer in r9
    movq    %rdi, %rax        # rax = n
    movq    %rsi, %r8         # r8 = x
    movq    %rdx, %r9         # r9 = y

    # Zero the accumulator ymm0
    vpxor   %ymm0, %ymm0, %ymm0

    # Vectorized loop: process 4 doubles at a time
    # We process while we have at least 4 elements remaining
    cmpq    $4, %rax
    jl      .Lscalar_loop     # if n < 4, go straight to scalar loop

.Lvector_loop:
    # Load 4 doubles from x and multiply by 4 doubles from y
    vmovupd (%r8), %ymm1        # ymm1 = x[i..i+3]
    vmulpd  (%r9), %ymm1, %ymm1 # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0 # ymm0 += product

    addq    $32, %r8            # r8 += 4 * sizeof(double)
    addq    $32, %r9            # r9 += 4 * sizeof(double)
    subq    $4, %rax            # rax -= 4

    # Check if we can continue the vector loop
    cmpq    $4, %rax
    jge     .Lvector_loop

    # Reduce the four lanes of ymm0 to a scalar in xmm0
    # Add upper 128 bits to lower 128 bits
    vextracti128 $1, %ymm0, %xmm1  # xmm1 = upper 128 bits of ymm0
    vaddpd  %xmm0, %xmm1, %xmm0    # xmm0 = lower 128 bits + upper 128 bits

    # Now xmm0 contains two doubles: [lane0+lane2, lane1+lane3]
    # Add them together
    # Use vshufpd to swap the two doubles
    vshufpd $0x01, %xmm0, %xmm0, %xmm1  # xmm1 = [b, a] (swapped)
    vaddsd  %xmm1, %xmm0, %xmm0          # xmm0 = a + b

    # Now handle remaining scalar elements (0 to 3)
.Lscalar_loop:
    testq   %rax, %rax
    jle     .Ldone

    # xmm0 += x[i] * y[i]
    vmovsd  (%r8), %xmm2        # xmm2 = x[i]
    vmulsd  (%r9), %xmm2, %xmm2 # xmm2 = x[i] * y[i]
    vaddsd  %xmm2, %xmm0, %xmm0 # xmm0 += x[i] * y[i]

    addq    $8, %r8
    addq    $8, %r9
    subq    $1, %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
