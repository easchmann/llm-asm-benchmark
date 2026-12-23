.text
.globl trmv
.type trmv, @function
.size trmv, .-trmv

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rdi, %r10           # n
    movq    %rdx, %r11           # x base
    movq    %rcx, %r12           # y pointer
    movq    %rsi, %r13           # L base
    xorq    %r9, %r9             # i = 0

.L_outer:
    leaq    1(%r9), %r14         # len = i + 1

    movq    %r13, %r15           # ptr into L row
    movq    %r11, %r16           # ptr into x
    xorpd   %xmm0, %xmm0         # accumulator = 0

    # Process full groups of 2 doubles
    movq    %r14, %r17
    shrq    $1, %r17             # number of 2-element groups

.L_vec:
    testq   %r17, %r17
    jz      .L_tail
    movupd  (%r15), %xmm2
    movupd  (%r16), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $16, %r15
    addq    $16, %r16
    decq    %r17
    jmp     .L_vec

.L_tail:
    movq    %r14, %r17
    andq    $1, %r17
    testq   %r17, %r17
    jz      .L_store
    movsd   (%r15), %xmm2
    movsd   (%r16), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

.L_store:
    # Horizontal sum: xmm0 = [d0, d1] -> d0 + d1
    movhlps %xmm0, %xmm1         # xmm1[63:0] = xmm0[127:64] = d1
    addsd   %xmm1, %xmm0         # xmm0[63:0] = d0 + d1

    movsd   %xmm0, (%r12)        # y[i] = result

    # Advance to next row
    incq    %r9
    addq    $8, %r12             # y += 8
    leaq    (%r13, %r10, 8), %r13  # L row pointer += n*8
    cmpq    %r10, %r9
    jl      .L_outer

    ret
