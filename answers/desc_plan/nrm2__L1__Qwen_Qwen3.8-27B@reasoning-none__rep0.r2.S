    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # No callee-saved registers needed

    movq    %rdi, %r8      # r8 = n (remaining count)
    movq    %rsi, %r9      # r9 = x (current pointer)

    # Initialize accumulator s = 0.0
    xorpd   %xmm0, %xmm0

    # Main SSE2 loop: process 2 doubles at a time while r8 >= 2
.Lmain_loop_start:
    cmpq    $2, %r8
    jb      .Lmain_loop_end   # if r8 < 2, exit loop

    # Load 2 doubles from r9
    movupd  (%r9), %xmm1

    # Square them: xmm2 = xmm1 * xmm1
    mulpd   %xmm1, %xmm2

    # Accumulate: xmm0 += xmm2
    addpd   %xmm2, %xmm0

    # Advance pointer by 16 bytes (2 doubles)
    addq    $16, %r9

    # Decrement count by 2
    subq    $2, %r8

    # Repeat while r8 >= 2
    cmpq    $2, %r8
    jae     .Lmain_loop_start

.Lmain_loop_end:
    # Now r8 is 0 or 1
    # If r8 == 1, process the single remaining element
    test    $1, %r8
    jz      .Lcompute_sqrt    # if r8 == 0, skip to sqrt

    # r8 == 1: load and square the last element
    movsd   (%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

.Lcompute_sqrt:
    # Compute square root of accumulator
    sqrtsd  %xmm0, %xmm0

    # Return value is in xmm0
    ret

    .size nrm2, .-nrm2
