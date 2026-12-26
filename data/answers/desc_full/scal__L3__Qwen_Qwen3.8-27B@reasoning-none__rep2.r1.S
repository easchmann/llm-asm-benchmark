    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, xmm0 = a, rsi = x
    # n >= 1

    # Store 'a' in a register for reuse. We'll use xmm1 for the scalar a.
    movsd   xmm1, xmm0

    # We'll loop over the array.
    # rdx = counter (remaining elements)
    # rsi = pointer to current position

    movq    %rdi, %rdx        # rdx = n

.Lbody:
    testq   %rdx, %rdx
    je      .Ldone

    # Load x[i], multiply by a, store back
    movsd   xmm2, (%rsi)
    mulsd   xmm2, xmm1
    movsd   (%rsi), xmm2
    addq    $8, %rsi
    decq    %rdx
    jmp     .Lbody

.Ldone:
    ret

    .size scal, .-scal
