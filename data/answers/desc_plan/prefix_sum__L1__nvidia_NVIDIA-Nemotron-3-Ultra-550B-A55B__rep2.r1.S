.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # System V AMD64 ABI: n in %rdi, a in %rsi, out in %rdx
    # Return: void

    xorq    %rax, %rax              # running sum = 0
    movq    %rdi, %rcx              # rcx = n
    shrq    $1, %rcx                # rcx = n / 2 (number of 2-element vectors)
    testq   %rcx, %rcx
    jz      .L_scalar_tail          # if n < 2, skip vector loop

.L_vector_loop:
    # Load 2 elements from source array (unaligned 128-bit load)
    vmovdqu (%rsi), %xmm0           # xmm0 = [a[i], a[i+1]]

    # Intra-vector prefix sum: xmm0 = [a[i], a[i] + a[i+1]]
    vpsrldq $8, %xmm0, %xmm1        # xmm1 = [0, a[i]] (shift right 8 bytes)
    vpaddq  %xmm1, %xmm0, %xmm0     # xmm0 = [a[i], a[i]+a[i+1]]

    # Broadcast running sum to both lanes of xmm2
    vmovq   %rax, %xmm2             # xmm2[63:0] = running sum
    vpunpcklqdq %xmm2, %xmm2, %xmm2 # xmm2 = [running_sum, running_sum]

    # Add running sum to both elements
    vpaddq  %xmm2, %xmm0, %xmm0     # xmm0 = [sum+a[i], sum+a[i]+a[i+1]]

    # Store results to destination array (unaligned 128-bit store)
    vmovdqu %xmm0, (%rdx)

    # Extract new running sum (high element of xmm0) into rax
    vpsrldq $8, %xmm0, %xmm1        # xmm1 = [sum+a[i]+a[i+1], 0]
    vmovq   %xmm1, %rax             # rax = updated running sum

    # Advance pointers by 16 bytes (2 elements)
    addq    $16, %rsi
    addq    $16, %rdx

    # Loop until all vector pairs processed
    decq    %rcx
    jnz     .L_vector_loop

.L_scalar_tail:
    # Handle final element when n is odd
    testq   $1, %rdi                # check if n is odd
    jz      .L_done                 # if even, we're done

    movq    (%rsi), %r8             # load last element
    addq    %rax, %r8               # add running sum
    movq    %r8, (%rdx)             # store result

.L_done:
    ret

.size prefix_sum, .-prefix_sum
