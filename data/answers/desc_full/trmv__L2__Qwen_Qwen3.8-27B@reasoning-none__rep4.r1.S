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

    # Handle i = 0: y[0] = L[0][0] * x[0]
    movsd   (%r12), %xmm0     # L[0][0]
    movsd   (%r13), %xmm1     # x[0]
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r14)

    # Loop over i = 1 .. n-1
    movq    $1, %r9           # i
    cmpq    %r11, %r9
    jge     2f

1:
    # For each i: y[i] = sum_{j=0}^{i} L[i][j] * x[j]
    # Compute base offset for row i of L and element i of y
    movq    %r11, %rax
    mulq    %r9, %rax         # rax = i * n (in elements, not bytes)
    movq    %rax, %r8
    shlq    $3, %r8           # r8 = i * n * 8 = byte offset for L[i][0]
    addq    %r12, %r8         # r8 = pointer to L[i][0]
    leaq    (%r14, %rax, 8), %r10   # r10 = pointer to y[i]

    # Start with j=0
    movsd   (%r8), %xmm2      # L[i][0]
    movsd   (%r13), %xmm3     # x[0]
    mulsd   %xmm3, %xmm2      # xmm2 = L[i][0] * x[0]

    # Inner loop j = 1 .. i
    movq    $1, %rcx          # j = 1
    testq   %rcx, %rcx
    jge     3b                # always true, but we check j <= i

3:
    cmpq    %r9, %rcx
    jg      4f                # if j > i, exit inner loop

    # Compute L[i][j]: offset = i*n + j
    # We have r8 pointing to L[i][0], so L[i][j] is at r8 + j*8
    movq    %rcx, %rax
    shlq    $3, %rax          # rax = j * 8
    leaq    (%r8, %rax), %rax # rax = &L[i][j]

    movsd   (%rax), %xmm0     # L[i][j]
    leaq    (%r13, %rax), %rax # rax = &x[j]
    movsd   (%rax), %xmm1     # x[j]
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2      # xmm2 += L[i][j] * x[j]

    incq    %rcx              # j++
    jmp     3b

4:
    movsd   %xmm2, (%r10)     # y[i] = accumulator

    incq    %r9               # i++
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
