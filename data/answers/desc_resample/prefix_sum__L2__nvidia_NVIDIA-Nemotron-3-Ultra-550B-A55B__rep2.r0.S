.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (count)
    # rsi = a (input pointer)
    # rdx = out (output pointer)
    # rax = running carry (prefix sum of previous elements)

    xorq    %rax, %rax            # carry = 0
    cmpq    $4, %rdi
    jl      .L_scalar_loop        # if n < 4, jump to scalar cleanup

.L_vector_loop:
    # Load 4 elements (32 bytes)
    vmovdqu (%rsi), %ymm0

    # In-lane inclusive scan (2 elements per 128-bit lane)
    # ymm0 = [a0, a1, a2, a3]
    vpslldq $8, %ymm0, %ymm1      # ymm1 = [0, a0, 0, a2]
    vpaddq  %ymm1, %ymm0, %ymm0   # ymm0 = [a0, a0+a1, a2, a2+a3]

    # Cross-lane scan: add high element of lane 0 (a0+a1) to lane 1
    vextracti128 $0, %ymm0, %xmm1     # xmm1 = [a0, a0+a1] (low lane)
    vextracti128 $1, %ymm0, %xmm2     # xmm2 = [a2, a2+a3] (high lane)
    vpextrq      $1, %xmm1, %r8       # r8 = a0+a1
    vmovq        %r8, %xmm3           # xmm3 = [a0+a1, 0]
    vpinsrq      $1, %r8, %xmm3, %xmm3 # xmm3 = [a0+a1, a0+a1]
    vpaddq       %xmm3, %xmm2, %xmm2  # xmm2 = [a2+a0+a1, a2+a3+a0+a1]
    vinserti128  $1, %xmm2, %ymm0, %ymm0 # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add global carry (sum of all previous chunks)
    vmovq        %rax, %xmm1
    vpbroadcastq %xmm1, %ymm1         # ymm1 = [carry, carry, carry, carry]
    vpaddq       %ymm1, %ymm0, %ymm0  # ymm0 += carry

    # Store result
    vmovdqu %ymm0, (%rdx)

    # Extract new carry (last element of ymm0, index 3)
    vpextrq $3, %ymm0, %rax

    # Advance pointers and counters
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .L_vector_loop

.L_scalar_loop:
    testq   %rdi, %rdi
    jz      .L_done

    movq    (%rsi), %r8
    addq    %r8, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .L_scalar_loop

.L_done:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
