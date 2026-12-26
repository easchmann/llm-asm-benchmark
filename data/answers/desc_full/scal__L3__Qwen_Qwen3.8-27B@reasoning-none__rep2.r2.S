    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, xmm0 = a, rsi = x
    # n >= 1

    # Store 'a' in xmm1 for reuse
    movsd   (%rsi), (%rsi)   # dummy to avoid confusion; actually let's do it properly
    # Actually, just move xmm0 to xmm1
    movsd   xmm0, xmm1

    # rdx = remaining elements
    movq    %rdi, %rdx

.Lbody:
    testq   %rdx, %rdx
    je      .Ldone

    # Load x[i] into xmm2
    movsd   (%rsi), xmm2
    # Multiply by a (in xmm1)
    mulsd   xmm1, xmm2
    # Store back
    movsd   xmm2, (%rsi)

    addq    $8, %rsi
    decq    %rdx
    jmp     .Lbody

.Ldone:
    ret

    .size scal, .-scal
