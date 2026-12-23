    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n (long, count)
    # rsi = x (const double *)
    # Returns double in xmm0

    # Check if n == 0 (though spec says n >= 1, handle just in case)
    testq %rdi, %rdi
    je  .L_done

    # Initialize sum to 0 in xmm0
    xorpd %xmm0, %xmm0      # xmm0 = 0.0

    # Set up pointers and count
    movq %rsi, %rax         # rax = current pointer to x
    movq %rdi, %rcx         # rcx = remaining count

.L_scalar_loop:
    movsd (%rax), %xmm1     # load x[i]
    mulsd %xmm1, %xmm1      # x[i] * x[i]
    addsd %xmm1, %xmm0      # sum += x[i]*x[i]
    addq $8, %rax           # next element
    decq %rcx
    jnz .L_scalar_loop

.L_sqrt:
    sqrtpd %xmm0, %xmm0     # sqrt(sum)
    ret

.L_done:
    xorpd %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
