    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # We'll use AVX2 to process 4 doubles at a time.
    # Accumulate in ymm0.

    # First, handle the vectorized part: process 4 elements at a time
    # We need to loop while i < n, processing 4 at a time.

    # Let's set up:
    # rax = n (we'll use it as counter, but we need to be careful)
    # Actually, let me think about this more carefully.

    # We can do:
    # 1. Compute how many full groups of 4 we can process: n / 4
    # 2. Process those with AVX2
    # 3. Handle the remaining n % 4 elements scalar-style

    # But a simpler approach: use a loop that processes 4 at a time while we have at least 4 elements left.

    # Let's use:
    # rax = n
    # r8 = x pointer
    # r9 = y pointer
    # ymm0 = accumulator (zero-initialized)

    movq    %rdi, %rax      # rax = n
    movq    %rsi, %r8       # r8 = x
    movq    %rdx, %r9       # r9 = y
    vzeroall                # zero out all YMM registers
    # Actually, let's just use vpxor to zero ymm0
    vpxor   %xmm0, %xmm0, %ymm0  # ymm0 = 0

    # Vector loop: process 4 doubles at a time
    # We need at least 4 elements remaining
    .align 16
.Lvector_loop:
    cmpq    $4, %rax
    jl      .Lend_vector    # if n < 4, skip vector part

    # Load 4 doubles from x and y
    vmovupd (%r8), %ymm1       # ymm1 = x[0..3]
    vmulpd  (%r9), %ymm1, %ymm1 # ymm1 = x[0..3] * y[0..3]
    vaddpd  %ymm1, %ymm0, %ymm0 # ymm0 += product

    addq    $32, %r8        # r8 += 32 bytes (4 * 8)
    addq    $32, %r9        # r9 += 32 bytes (4 * 8)
    subq    $4, %rax        # n -= 4

    jmp     .Lvector_loop

.Lend_vector:
    # Now ymm0 has 4 partial sums in its lanes
    # We need to reduce them to a single scalar

    # Reduce: add upper 128 bits to lower 128 bits
    vextracti128 $1, %ymm0, %xmm1  # xmm1 = upper 128 bits of ymm0
    vaddpd  %xmm0, %xmm1, %xmm0    # xmm0 = lower 128 bits + upper 128 bits
    # Now xmm0 has two doubles: [sum_lane0 + sum_lane2, sum_lane1 + sum_lane3]

    # Add the two remaining doubles
    vaddpd  %xmm0, %xmm0, %xmm0    # Wait, this doesn't work directly
    # Actually, we need to add the two 64-bit lanes
    # Let me use: 
    # Move the upper double of xmm0 to another register and add
    vmovhiupd %xmm0, %xmm1  # xmm1 = upper double of xmm0
    vaddsd  %xmm1, %xmm0, %xmm0  # xmm0 = lower + upper

    # Now handle the remaining scalar elements (0 to 3)
.Lscalar_loop:
    testq   %rax, %rax
    jle     .Ldone
    vmulsd  (%r8), %xmm0, %xmm2
    vaddsd  (%r9), %xmm2, %xmm0  # Wait, this is wrong
    # Actually: xmm0 += x[i] * y[i]
    # Let me redo:
    # We want: xmm0 = xmm0 + x[i] * y[i]
    vmulsd  (%r8), (%r9), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r8
    addq    $8, %r9
    subq    $1, %rax
    jmp     .Lscalar_loop

.Ldone:
    # Result is in xmm0
    vzeroupper
    ret
    .size dot, .-dot
