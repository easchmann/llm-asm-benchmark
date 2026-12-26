.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # System V AMD64 ABI:
    # RDI = n (number of elements, long)
    # RSI = a (input array, const long*)
    # RDX = out (output array, long*)

    xorps   %xmm2, %xmm2            # xmm2 = carry vector [0, 0]

    movq    %rdi, %rcx              # rcx = n
    shrq    $1, %rcx                # rcx = n / 2 (number of 2-element chunks)
    testq   %rcx, %rcx
    jz      .scalar_tail            # if n < 2, skip vector loop

.loop:
    movdqu  (%rsi), %xmm0           # load 2 elements (16 bytes) from a
    movdqu  %xmm0, %xmm1            # copy for shift
    psrldq  $8, %xmm1               # shift right 8 bytes: [a0, a1] -> [0, a0]
    paddq   %xmm1, %xmm0            # inclusive scan within pair: [a0, a0+a1]
    paddq   %xmm2, %xmm0            # add running carry to both lanes
    movdqu  %xmm0, (%rdx)           # store 2 results to out

    # extract high 64 bits (inclusive sum of this pair) for next carry
    movdqu  %xmm0, %xmm1
    psrldq  $8, %xmm1               # xmm1 = [0, high]
    movq    %xmm1, %rax             # rax = high 64 bits

    # broadcast new carry to both lanes of xmm2
    movq    %rax, %xmm2
    punpcklqdq %xmm2, %xmm2         # xmm2 = [rax, rax]

    addq    $16, %rsi               # advance input pointer by 2 elements
    addq    $16, %rdx               # advance output pointer by 2 elements
    decq    %rcx
    jnz     .loop

.scalar_tail:
    testq   $1, %rdi                # check if n is odd (original n in rdi)
    jz      .done

    # Process final single element when n is odd
    movq    %xmm2, %rax             # extract carry (low 64 bits of broadcast vector)
    addq    (%rsi), %rax            # add last input element a[n-1]
    movq    %rax, (%rdx)            # store final result out[n-1]

.done:
    ret
.size prefix_sum, .-prefix_sum
