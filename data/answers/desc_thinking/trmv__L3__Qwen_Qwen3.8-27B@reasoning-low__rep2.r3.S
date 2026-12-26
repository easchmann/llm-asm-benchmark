.text
.globl trmv
.type trmv, @function
.size trmv, .-trmv

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rdi, %r8            # n
    xorq    %r9, %r9             # i = 0
    movq    %rdx, %r10           # x base
    movq    %rcx, %r11           # y pointer
    movq    %rsi, %r13           # L row pointer

.L_outer:
    leaq    1(%r9), %r14         # i + 1 = length of dot product

    movq    %r13, %r15           # ptr into L row
    movq    %r10, %r16           # ptr into x

    xorpd   %xmm0, %xmm0         # accumulator = 0

    # Process full groups of 2 doubles
    movq    %r14, %r17
    shrq    $1, %r17             # number of 2-element groups

.L_vec:
    testq   %r17, %r17
    jz      .L_tail_start
    movupd  (%r15), %xmm2
    movupd  (%r16), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $16, %r15
    addq    $16, %r16
    decq    %r17
    jmp     .L_vec

.L_tail_start:
    movq    %r14, %r17
    andq    $1, %r17

.L_tail:
    testq   %r17, %r17
    jz      .L_store
    movsd   (%r15), %xmm2
    movsd   (%r16), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %r15
    addq    $8, %r16
    decq    %r17
    jmp     .L_tail

.L_store:
    # Horizontal sum: [d0, d1] -> d0 + d1
    movhpd  %xmm0, %xmm1         # xmm1 low = high element of xmm0
    addsd   %xmm1, %xmm0         # d0 + d1

    movsd   %xmm0, (%r11)        # y[i] = result

    # Advance to next row
    incq    %r9
    addq    $8, %r11             # y += 8
    leaq    (%r13, %r8, 8), %r13  # L row pointer += n*8
    cmpq    %r8, %r9
    jl      .L_outer

    ret
