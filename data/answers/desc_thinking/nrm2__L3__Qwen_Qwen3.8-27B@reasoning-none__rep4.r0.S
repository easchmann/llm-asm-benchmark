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
    jle     .Lreturn_zero

    movq    %rsi, %r8          # r8 = pointer to current element
    movq    %rdi, %rcx         # rcx = remaining count

    xorpd   %xmm0, %xmm0       # sum = 0.0

.Lloop:
    movsd   (%r8), %xmm1       # load x[i]
    addsd   %xmm1, %xmm0       # wait, this is wrong. We need sum of squares.
    # Let me restart the logic properly.

    # Actually let me rewrite this more carefully.

    # The correct algorithm:
    # sum = 0
    # for i in 0..n-1:
    #     sum += x[i] * x[i]
    # return sqrt(sum)

    # Let me restart:

.Lstart:
    # %rdi = n
    # %rsi = x
    test    %rdi, %rdi
    jle     .Lret_zero

    movq    %rsi, %r8          # r8 = pointer to x
    movq    %rdi, %rcx         # rcx = n (remaining count)

    xorpd   %xmm0, %xmm0       # xmm0 = sum (accumulator)

.Lbody:
    # Load x[i]
    movsd   (%r8), %xmm1       # xmm1 = x[i]
    # square it: xmm1 * xmm1
    mulsd   %xmm1, %xmm1
    # add to sum
    addsd   %xmm1, %xmm0
    # increment pointer
    addq    $8, %r8
    # decrement count
    decq    %rcx
    jne     .Lbody

    # sqrt(sum)
    sqrtsd  %xmm0, %xmm0
    ret

.Lret_zero:
    xorpd   %xmm0, %xmm0
    ret

    .size   nrm2, .-nrm2
