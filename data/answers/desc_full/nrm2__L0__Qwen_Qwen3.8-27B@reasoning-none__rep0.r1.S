    .globl nrm2
    .type nrm2, @function

nrm2:
    # nrm2(long n, const double *x)
    # rdi = n
    # rsi = x
    # returns double in xmm0

    testq %rdi, %rdi
    je .Lret_zero

    # Accumulator in xmm0, initially 0.0
    xorpd %xmm0, %xmm0

    # Process elements one at a time for correctness
    # This is simple and works for any n >= 1
    .Lloop:
        movsd (%rsi), %xmm1       # xmm1 = x[i]
        mulsd %xmm1, %xmm1        # xmm1 = x[i] * x[i]
        addsd %xmm1, %xmm0        # xmm0 += x[i]^2
        addq $8, %rsi             # x += 1 double
        decq %rdi                 # n--
        jnz .Lloop

    # Compute sqrt
    sqrtsd %xmm0, %xmm0
    ret

.Lret_zero:
    xorpd %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
