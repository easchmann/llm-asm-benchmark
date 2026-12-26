/* prefix_sum.S - SSE2 implementation of prefix sum */
.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* Arguments (System V AMD64 ABI):
     *   RDI = n (long)
     *   RSI = a (const long*)
     *   RDX = out (long*)
     *
     * Caller-saved registers used: RAX, RCX, R8, R9
     *                            XMM0-XMM1
     * No callee-saved registers used.
     */

    /* ---- Setup ------------------------------------------------------ */
    movq    %rdi, %rax          # rax = n
    shrq    $1, %rax            # rax = n / 2 (number of 2-element chunks)
    movq    %rax, %rcx          # rcx = chunk counter
    andq    $1, %rdi            # rdi = n % 2 (remainder)
    movq    %rdi, %r8           # r8 = remainder counter (0 or 1)
    xorq    %rax, %rax          # rax = running prefix sum (scalar), initially 0
    movq    %rdx, %rdi          # rdi = output pointer (out)
    /* rsi already = input pointer (a) */

    /* ---- Vector loop (SSE2, 2 elements per iteration) --------------- */
    testq   %rcx, %rcx
    jz      .L_scalar_loop

.L_vector_loop:
    movdqu  (%rsi), %xmm0       # load 2 elements (16 bytes) from a

    /* Inclusive prefix scan of 2 elements inside xmm0:
     * xmm0 = [a0, a1] -> [a0, a0+a1] */
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1           # xmm1 = [0, a0]
    paddq   %xmm1, %xmm0        # xmm0 = [a0, a0+a1]

    /* Add running sum to both lanes */
    movq    %rax, %xmm1         # low 64 bits = running sum
    punpcklqdq %xmm1, %xmm1     # xmm1 = [running_sum, running_sum]
    paddq   %xmm1, %xmm0        # add running sum to each element

    /* Store results */
    movdqu  %xmm0, (%rdi)       # store 2 prefix sums to out

    /* Extract new running sum (second element of xmm0) */
    psrldq  $8, %xmm0           # shift high qword to low position
    movq    %xmm0, %rax         # rax = new running total

    /* Advance pointers */
    addq    $16, %rsi           # a += 2 elements
    addq    $16, %rdi           # out += 2 elements

    decq    %rcx
    jnz     .L_vector_loop

    /* ---- Scalar remainder loop (0-1 element) ------------------------ */
.L_scalar_loop:
    testq   %r8, %r8
    jz      .L_done

.L_scalar_iter:
    movq    (%rsi), %r9         # load next element
    addq    %r9, %rax           # update running sum
    movq    %rax, (%rdi)        # store prefix sum
    addq    $8, %rsi            # a += 1 element
    addq    $8, %rdi            # out += 1 element
    decq    %r8
    jnz     .L_scalar_iter

.L_done:
    ret

.size prefix_sum, .-prefix_sum
