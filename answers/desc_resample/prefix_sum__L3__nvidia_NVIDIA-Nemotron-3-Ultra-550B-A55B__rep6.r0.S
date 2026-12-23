.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments:
    #   rdi = n (number of elements, >=1)
    #   rsi = a (input array)
    #   rdx = out (output array)

    xorq    %rax, %rax            # running_sum = 0
    movq    %rdi, %rcx            # copy n
    shrq    $1, %rcx              # rcx = n / 2 (number of 2-element iterations)
    testq   %rcx, %rcx
    jz      .Lodd_check           # if n < 2, skip vector loop

.Lvector_loop:
    movdqu  (%rsi), %xmm0         # load 2 elements from a (unaligned)
    addq    $16, %rsi             # advance a pointer

    # Inclusive prefix sum of the two elements in xmm0:
    # xmm0 = [a0, a1]
    movdqa  %xmm0, %xmm1
    psrldq  $8, %xmm1             # xmm1 = [0, a0]
    paddq   %xmm1, %xmm0          # xmm0 = [a0, a0+a1]

    # Extract chunk_sum = a0+a1 (high 64 bits of xmm0)
    movdqa  %xmm0, %xmm2
    psrldq  $8, %xmm2
    movq    %xmm2, %r8            # r8 = chunk_sum

    # Add running_sum to both elements
    movq    %rax, %xmm1
    punpcklqdq %xmm1, %xmm1       # duplicate running_sum to both 64-bit lanes
    paddq   %xmm1, %xmm0          # xmm0 = [running_sum+a0, running_sum+a0+a1]

    movdqu  %xmm0, (%rdx)         # store to out
    addq    $16, %rdx             # advance out pointer

    addq    %r8, %rax             # running_sum += chunk_sum
    decq    %rcx
    jnz     .Lvector_loop

.Lodd_check:
    testq   $1, %rdi              # check if n is odd
    jz      .Ldone

    # Process the last element (scalar)
    movq    (%rsi), %r8           # load last element
    addq    %r8, %rax             # running_sum += last element
    movq    %rax, (%rdx)          # store final prefix sum

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
