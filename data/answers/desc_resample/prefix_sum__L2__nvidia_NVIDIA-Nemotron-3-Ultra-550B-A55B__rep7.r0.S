.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (int64)
    # rsi = a (const int64*)
    # rdx = out (int64*)

    movq    %rdi, %rcx            # rcx = n
    shrq    $2, %rcx              # rcx = n / 4 (vector iterations)
    xorq    %rax, %rax            # rax = carry (running sum) = 0
    testq   %rcx, %rcx
    jz      .Lremainder           # if n < 4, skip vector loop

.Lvec_loop:
    # Load 4 elements (32 bytes)
    vmovdqu (%rsi), %ymm0
    addq    $32, %rsi

    # Horizontal inclusive scan (prefix sum) within the 4 lanes
    # Step 1: Add adjacent pairs within 128-bit lanes (stride 1)
    vmovdqa %ymm0, %ymm1
    vpsrldq $8, %ymm1, %ymm1      # shift right 8 bytes (1 qword) within lanes
    vpaddq  %ymm1, %ymm0, %ymm0   # ymm0 = [a0, a0+a1, a2, a2+a3]

    # Step 2: Propagate high element of low lane (index 1) to high lane
    vextracti128 $0, %ymm0, %xmm1     # xmm1 = [a0, a0+a1] (low lane)
    vpextrq      $1, %xmm1, %r8       # r8 = a0+a1 (element 1)
    vmovq        %r8, %xmm1           # xmm1[63:0] = r8
    vpbroadcastq %xmm1, %xmm1         # xmm1 = [r8, r8]
    vxorps       %ymm1, %ymm1, %ymm1  # ymm1 = 0
    vinserti128  $1, %xmm1, %ymm1, %ymm1 # ymm1 = [0, 0, r8, r8] (high lane)
    vpaddq       %ymm1, %ymm0, %ymm0  # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running carry from previous iteration
    vmovq        %rax, %xmm1          # xmm1[63:0] = carry
    vpbroadcastq %xmm1, %ymm1         # ymm1 = [carry, carry, carry, carry]
    vpaddq       %ymm1, %ymm0, %ymm0  # ymm0 += carry

    # Store result
    vmovdqu %ymm0, (%rdx)
    addq    $32, %rdx

    # Update carry = last element of ymm0 (index 3)
    vextracti128 $1, %ymm0, %xmm1     # xmm1 = [elem2, elem3]
    vpextrq      $1, %xmm1, %rax      # rax = elem3

    decq    %rcx
    jnz     .Lvec_loop

.Lremainder:
    # Handle remaining 0..3 elements (n % 4)
    andq    $3, %rdi
    jz      .Lend
    movq    %rdi, %rcx

.Lscalar_loop:
    movq    (%rsi), %r8
    addq    %rax, %r8         # add carry
    movq    %r8, (%rdx)       # store
    movq    %r8, %rax         # update carry
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Lend:
    ret

.size prefix_sum, .-prefix_sum
