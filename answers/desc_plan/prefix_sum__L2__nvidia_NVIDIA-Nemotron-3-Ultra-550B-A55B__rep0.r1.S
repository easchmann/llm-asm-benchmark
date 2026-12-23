.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # RDI = n (number of elements)
    # RSI = a (input array)
    # RDX = out (output array)

    vxorps  %xmm2, %xmm2, %xmm2          # zero the carry vector (broadcast 0 to both lanes)

    movq    %rdi, %rcx                   # rcx = n
    shrq    $1, %rcx                     # rcx = n / 2 (number of 2-element chunks)
    testq   %rcx, %rcx
    jz      .scalar_tail                 # if n < 2, skip vector loop

.loop:
    vmovdqu (%rsi), %xmm0                # load 2 elements (16 bytes) from input
    vpsrldq $8, %xmm0, %xmm1             # shift right 8 bytes: [x0, x1] -> [0, x0]
    vpaddq  %xmm1, %xmm0, %xmm0          # inclusive scan within pair: [x0, x0+x1]
    vpaddq  %xmm2, %xmm0, %xmm0          # add running carry to both lanes
    vmovdqu %xmm0, (%rdx)                # store 2 results to output

    vpextrq $1, %xmm0, %rax              # extract high lane (inclusive sum of this pair)
    # Broadcast new carry to both lanes of xmm2 using SSE2 instructions (AVX2 vpbroadcastq not used)
    vmovq   %rax, %xmm2                  # move carry to low 64 bits of xmm2
    vpunpcklqdq %xmm2, %xmm2, %xmm2      # unpack low qword to both lanes: [carry, carry]

    addq    $16, %rsi                    # advance input pointer by 2 elements
    addq    $16, %rdx                    # advance output pointer by 2 elements
    decq    %rcx
    jnz     .loop

.scalar_tail:
    testq   $1, %rdi                     # check if n is odd (original n in rdi)
    jz      .done

    # Process the final single element when n is odd
    vmovq   %xmm2, %rax                  # extract carry (low 64 bits of broadcast vector)
    addq    (%rsi), %rax                 # add last input element
    movq    %rax, (%rdx)                 # store final result

.done:
    ret
.size prefix_sum, .-prefix_sum
