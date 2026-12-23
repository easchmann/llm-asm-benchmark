    .text
    .globl nrm2
    .p2align 4

nrm2:
    # double nrm2(long n, const double *x)
    # %rdi = n
    # %rsi = x
    # Returns double in %xmm0

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %r12 = x pointer
    # %r13 = n (remaining count)
    # %xmm0 = accumulator (sum of squares)

    movq    %rsi, %r12
    movq    %rdi, %r13
    xorpd   %xmm0, %xmm0

    # Loop through each element
.Lnrm2_loop:
    testq   %r13, %r13
    jle     .Lnrm2_end

    # Load x[i]
    movsd   (%r12), %xmm1

    # Square it: xmm1 = xmm1 * xmm1
    mulsd   %xmm1, %xmm1

    # Add to accumulator: xmm0 += xmm1
    addsd   %xmm1, %xmm0

    # Advance pointer
    addq    $8, %r12

    # Decrement count
    decq    %r13

    jmp     .Lnrm2_loop

.Lnrm2_end:
    # Result = sqrt(xmm0)
    sqrtsd  %xmm0, %xmm0

    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
