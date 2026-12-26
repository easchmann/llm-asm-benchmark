.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)

    xorq    %rax, %rax            # running sum = 0
    movq    %rdi, %rcx            # copy n to rcx
    shrq    $2, %rcx              # rcx = n / 4 (vector iterations)
    testq   %rcx, %rcx
    jz      .L_scalar_setup       # if n < 4, skip vector loop

.L_vector_loop:
    vmovdqu (%rsi), %ymm0         # load 4 x 64-bit integers from a
    vpbroadcastq %rax, %ymm1      # broadcast running sum to all 4 lanes
    vpaddq  %ymm1, %ymm0, %ymm0   # add running sum to each element (prefix sum for this chunk)
    vmovdqu %ymm0, (%rdx)         # store 4 results to out
    vextracti128 $1, %ymm0, %xmm1 # extract high 128 bits (elements 2 and 3)
    vpextrq $1, %xmm1, %rax       # extract element 3 (index 1 of xmm1) as new running sum
    addq    $32, %rsi             # advance input pointer by 4 * 8 bytes
    addq    $32, %rdx             # advance output pointer by 4 * 8 bytes
    decq    %rcx
    jnz     .L_vector_loop

.L_scalar_setup:
    andq    $3, %rdi              # rdi = n % 4 (remaining elements)
    testq   %rdi, %rdi
    jz      .L_done

.L_scalar_loop:
    movq    (%rsi), %r8           # load next element
    addq    %r8, %rax             # update running sum
    movq    %rax, (%rdx)          # store prefix sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .L_scalar_loop

.L_done:
    vzeroupper                    # clean upper YMM state for SSE compatibility
    ret

.size prefix_sum, .-prefix_sum
