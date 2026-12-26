    .globl trmv
    .type trmv, @function

trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12

    # rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rdi, %r12
    salq    $3, %r12          # r12 = n * 8 (row stride in bytes)

    xorl    %eax, %eax        # i = 0
    movq    %rsi, %r8         # r8 = pointer to current row in L
    movq    %rcx, %r10        # r10 = pointer to current element in y

.L_outer_loop:
    # Compute k = i + 1
    movl    %eax, %ecx
    incl    %ecx              # ecx = k

    # v_iter = k / 2, tail = k % 2
    movl    %ecx, %edx
    andl    $1, %edx          # edx = k % 2
    shr     $1, %ecx          # ecx = k / 2

    # Initialize inner loop pointers
    movq    %r8, %r9          # r9 = L row pointer (for inner loop)
    movq    %rdx, %r11        # r11 = x pointer (for inner loop)

    # Zero accumulator
    pxor    %xmm0, %xmm0

    # Vector loop: process 2 doubles per iteration
    testl   %ecx, %ecx
    jz      .L_skip_vector

.L_vec_loop:
    movupd  %xmm3, (%r11)     # load x[2j], x[2j+1]
    movupd  %xmm2, (%r9)      # load L[i][2j], L[i][2j+1]
    mulpd   %xmm3, %xmm2      # component-wise multiply
    addpd   %xmm2, %xmm0      # accumulate
    addq    $16, %r9
    addq    $16, %r11
    decl    %ecx
    jnz     .L_vec_loop

.L_skip_vector:
    # Scalar tail: process 1 remaining double if k is odd
    testl   %edx, %edx
    jz      .L_finish_row

    movsd   %xmm2, (%r9)      # load L[i][i]
    mulsd   (%r11), %xmm2     # multiply by x[i]
    addsd   %xmm2, %xmm0      # add to low lane of accumulator
    addq    $8, %r9
    addq    $8, %r11

.L_finish_row:
    # Horizontal sum of the two lanes in xmm0
    movhlps %xmm1, %xmm0      # xmm1 low = xmm0 high
    addpd   %xmm1, %xmm0      # xmm0 low = sum of both lanes
    movsd   %xmm0, (%r10)     # store to y[i]

    # Update outer loop pointers
    addq    $8, %r10          # next y element
    addq    %r12, %r8         # next L row
    incl    %eax              # i++

    cmpq    %r12, %rax
    jl      .L_outer_loop

    popq    %r12
    popq    %rbp
    ret

    .size trmv, .-trmv
