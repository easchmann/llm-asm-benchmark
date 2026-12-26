    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11        # n
    movq    %rsi, %r12        # L
    movq    %rdx, %r13        # x
    movq    %rcx, %r14        # y

    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%r14)

    # i starts at 1
    movq    $1, %r9           # i
    testq   %r9, %r9
    jg      1f
    jmp     2f

1:
    # Loop over i = 1 .. n-1
    # For each i: y[i] = L[i][0]*x[0]
    movq    %r11, %rax
    movq    %r11, %rdx
    mulq    %r9, %rax         # rax = i * n
    addq    %rax, %r12
    addq    %rax, %r14
    movsd   0(,%r12), %xmm0
    movsd   0(,%r13), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 0(,%r14)

    # Inner loop j = 1 .. i-1
    movq    $1, %r10          # j
    # j goes from 1 to i-1, so while j < i
    # r15 will hold the accumulator for y[i]
    movsd   %xmm0, %xmm2      # xmm2 = current y[i]
    addq    $1, %r12          # L pointer now points to L[i][1]
    addq    $1, %r13          # x pointer now points to x[1]

    # Loop: while j < i
    # r9 = i, r10 = j
    # At each step: y[i] += L[i][j] * x[j]
    # j < i means r10 < r9
    # But note: the inner loop should run while j < i, and at the end j = i-1
    # Actually we want j from 1 to i-1, so j < i is the condition
    # But wait: we also need to stop when j >= i

    # Let's restructure: 
    # We've already done j=0 contribution in xmm2
    # Now j=1 to i-1: that's while j < i
    # Since j starts at 1 and we need j < i, and i >= 1
    # If i == 1, then j=1 is not < i=1, so loop doesn't execute. Good.

3:
    cmpq    %r9, %r10
    jge     4f                # if j >= i, exit inner loop

    movsd   0(,%r12), %xmm0   # L[i][j]
    movsd   0(,%r13), %xmm1   # x[j]
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2      # y[i] += L[i][j] * x[j]

    addq    $1, %r10          # j++
    addq    $8, %r12          # L pointer advances by one double
    addq    $8, %r13          # x pointer advances by one double
    jmp     3b

4:
    movsd   %xmm2, 0(,%r14)   # store y[i]

    addq    $1, %r9           # i++
    cmpq    %r11, %r9
    jl      1b

2:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
