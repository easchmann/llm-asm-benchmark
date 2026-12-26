    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # r8: remaining count
    # r9: current pointer
    # xmm0: accumulator (both lanes used for pairwise accumulation)
    # xmm1: scratch
    # xmm2: scratch

    movq    %rdi, %r8
    movq    %rsi, %r9

    xorpd   %xmm0, %xmm0

.Lmain_loop:
    cmpq    $2, %r8
    jb      .Lmain_loop_end

    movupd  (%r9), %xmm1
    mulpd   %xmm1, %xmm1
    addpd   %xmm1, %xmm0

    addq    $16, %r9
    subq    $2, %r8

    jmp     .Lmain_loop

.Lmain_loop_end:
    testq   $1, %r8
    jz      .Lhoriz_sum

    movsd   (%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

.Lhoriz_sum:
    # xmm0[0] = sum of squares at even indices (0,2,4,...) plus possibly last odd-count element
    # xmm0[1] = sum of squares at odd indices (1,3,5,...)
    # Need: total = xmm0[0] + xmm0[1]

    # Swap: use unpckhpd or shufpd to get the high element
    # Use: movhpd to move high to low of a temp
    movhpd  %xmm0, %xmm1   # xmm1[0] = xmm0[1], xmm1[1] unchanged
    addsd   %xmm1, %xmm0   # xmm0[0] = xmm0[0] + xmm0[1]

    sqrtsd  %xmm0, %xmm0

    ret

    .size nrm2, .-nrm2
