.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # RDI = n, RSI = a, RDX = out
    # Initialize running total (global carry) to 0
    xorq    %rax, %rax

    # Compute vector loop count (n/4) and remainder (n%4)
    movq    %rdi, %rcx        # rcx = n
    shrq    $2, %rcx          # rcx = n / 4 (vector iterations)
    movq    %rdi, %r8
    andq    $3, %r8           # r8 = n % 4 (scalar iterations)

    # Vector loop: process 4 elements (32 bytes) per iteration
    testq   %rcx, %rcx
    jz      .Lscalar

.Lvec:
    # Load 4 elements from a into YMM0 (AVX 256-bit load)
    vmovdqu (%rsi), %ymm0

    # Split YMM0 into two 128-bit lanes using AVX (not AVX2) instructions
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high lane (elements 2,3)
    # xmm0 already contains low lane (elements 0,1)

    # Inclusive prefix sum on low lane (xmm0) for 2 elements
    vpslldq $8, %xmm0, %xmm2        # xmm2 = xmm0 shifted left by 8 bytes
    vpaddq  %xmm2, %xmm0, %xmm0     # xmm0 = [a0, a0+a1]

    # Inclusive prefix sum on high lane (xmm1) for 2 elements
    vpslldq $8, %xmm1, %xmm2        # xmm2 = xmm1 shifted left by 8 bytes
    vpaddq  %xmm2, %xmm1, %xmm1     # xmm1 = [a2, a2+a3]

    # Extract carry from low lane (element 1 of xmm0 = a0+a1)
    vpextrq $1, %xmm0, %r9          # r9 = a0+a1

    # Broadcast carry to xmm2 (duplicate to two 64-bit lanes) using SSE2
    movq    %r9, %xmm2
    vpunpcklqdq %xmm2, %xmm2, %xmm2 # xmm2 = [carry, carry]
    vpaddq  %xmm2, %xmm1, %xmm1     # xmm1 = [a2+carry, a2+a3+carry]

    # Extract sum of all 4 elements (element 1 of xmm1 = a0+a1+a2+a3)
    vpextrq $1, %xmm1, %r10         # r10 = sum of 4 elements

    # Broadcast global carry (RAX) to xmm2
    movq    %rax, %xmm2
    vpunpcklqdq %xmm2, %xmm2, %xmm2 # xmm2 = [global_carry, global_carry]

    # Add global carry to both lanes
    vpaddq  %xmm2, %xmm0, %xmm0     # add global carry to low lane
    vpaddq  %xmm2, %xmm1, %xmm1     # add global carry to high lane

    # Merge high lane back into ymm0 using AVX
    vinsertf128 $1, %xmm1, %ymm0, %ymm0   # ymm0 = [xmm0, xmm1]

    # Store result to out
    vmovdqu %ymm0, (%rdx)

    # Update global carry: RAX += sum of 4 elements (r10)
    addq    %r10, %rax

    # Advance pointers
    addq    $32, %rsi
    addq    $32, %rdx

    # Decrement vector counter and loop
    decq    %rcx
    jnz     .Lvec

# Scalar loop: process remaining 0-3 elements
.Lscalar:
    testq   %r8, %r8
    jz      .Lend

.Lscalar_loop:
    movq    (%rsi), %r9       # load element
    addq    %r9, %rax         # running total += element
    movq    %rax, (%rdx)      # store prefix sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_loop

.Lend:
    ret
.size prefix_sum, .-prefix_sum
