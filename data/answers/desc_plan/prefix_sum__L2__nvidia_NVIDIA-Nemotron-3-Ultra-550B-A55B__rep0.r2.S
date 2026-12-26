.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # System V AMD64 ABI:
    # RDI = n (number of elements, long)
    # RSI = a (input array, const long*)
    # RDX = out (output array, long*)

    vxorps   %xmm2, %xmm2, %xmm2       # xmm2 = carry vector [0, 0]

    movq     %rdi, %rcx                # rcx = n
    shrq     $1, %rcx                  # rcx = n / 2 (number of 2-element chunks)
    testq    %rcx, %rcx
    jz       .scalar_tail              # if n < 2, skip vector loop

.loop:
    vmovdqu  (%rsi), %xmm0             # load 2 elements (16 bytes) from a
    vpsrldq  $8, %xmm0, %xmm1          # shift right 8 bytes: [a0, a1] -> [0, a0]
    vpaddq   %xmm1, %xmm0, %xmm0       # inclusive scan within pair: [a0, a0+a1]
    vpaddq   %xmm2, %xmm0, %xmm0       # add running carry to both lanes
    vmovdqu  %xmm0, (%rdx)             # store 2 results to out

    vpextrq  $1, %xmm0, %rax           # extract high 64 bits (inclusive sum of this pair)
    vpbroadcastq %rax, %xmm2           # broadcast new carry to both lanes of xmm2 (AVX2)

    addq     $16, %rsi                 # advance input pointer by 2 elements
    addq     $16, %rdx                 # advance output pointer by 2 elements
    decq     %rcx
    jnz      .loop

.scalar_tail:
    testq    $1, %rdi                  # check if n is odd (original n in rdi)
    jz       .done

    # Process final single element when n is odd
    vmovq    %xmm2, %rax               # extract carry (low 64 bits of broadcast vector)
    addq     (%rsi), %rax              # add last input element a[n-1]
    movq     %rax, (%rdx)              # store final result out[n-1]

.done:
    vzeroupper                         # good practice before returning to scalar code
    ret
.size prefix_sum, .-prefix_sum
