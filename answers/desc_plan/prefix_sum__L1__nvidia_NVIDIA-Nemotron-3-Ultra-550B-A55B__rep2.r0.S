.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Prologue: initialize running sum and vector loop counter
    xorq    %rax, %rax              # running sum = 0
    movq    %rdi, %rcx              # rcx = n
    shrq    $1, %rcx                # rcx = n / 2 (number of 2-element vectors)
    testq   %rcx, %rcx
    jz      .L_scalar_tail          # if n < 2, skip vector loop

.L_vector_loop:
    # Load 2 elements from source array (unaligned 128-bit load)
    movdqu  (%rsi), %xmm0           # xmm0 = [a[i], a[i+1]]

    # Intra-vector prefix sum: xmm0 = [a[i], a[i] + a[i+1]]
    movdqa  %xmm0, %xmm1
    psrldq  $8, %xmm1               # xmm1 = [0, a[i]]
    paddq   %xmm1, %xmm0            # xmm0 = [a[i], a[i]+a[i+1]]

    # Broadcast running sum to both lanes of xmm2
    movq    %rax, %xmm2             # xmm2[63:0] = running sum
    punpcklqdq %xmm2, %xmm2         # xmm2 = [running_sum, running_sum]

    # Add running sum to both elements
    paddq   %xmm2, %xmm0            # xmm0 = [running_sum+a[i], running_sum+a[i]+a[i+1]]

    # Store results to destination array (unaligned 128-bit store)
    movdqu  %xmm0, (%rdx)

    # Extract new running sum (high element of xmm0) into rax
    psrldq  $8, %xmm0               # shift high element to low lane
    movq    %xmm0, %rax             # rax = updated running sum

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
