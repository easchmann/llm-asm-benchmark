    .file   "nrm2.S"
    .globl  nrm2
    .text
    .p2align 4
    .type   nrm2, @function

nrm2:
    # double nrm2(long n, const double *x)
    # %rdi = n
    # %rsi = x
    # Returns result in %xmm0

    # Check if n is 0 (though problem says n >= 1, handle just in case)
    test    %rdi, %rdi
    jle     .Lret_zero

    movq    %rsi, %r8          # r8 = pointer to current element
    movq    %rdi, %rcx         # rcx = remaining count

    xorpd   %xmm0, %xmm0       # sum = 0.0

.Lloop:
    movsd   (%r8), %xmm1       # load x[i]
    mulsd   %xmm1, %xmm1       # x[i] * x[i]
    addsd   %xmm1, %xmm0       # sum += x[i]^2
    addq    $8, %r8            # advance pointer
    decq    %rcx               # decrement count
    jne     .Lloop

    sqrtsd  %xmm0, %xmm0       # sqrt(sum)
    ret

.Lret_zero:
    xorpd   %xmm0, %xmm0
    ret

    .size   nrm2, .-nrm2
