	.globl trmv
	.type trmv, @function

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # Save base pointers
    movq    %rsi, %r12      # r12 = L base
    movq    %rdx, %r13      # r13 = x base
    # %rcx = y base
    # %rdi = n

    # row_stride = n * 8
    movq    %rdi, %rbx
    salq    $3, %rbx         # rbx = row_stride

    xorl    %eax, %eax      # i = 0
    movq    %r12, %r8       # r8 = L row pointer (starts at L + 0)
    movq    %rcx, %r10      # r10 = y pointer

.L_outer_loop:
    # k = i + 1
    movl    %eax, %ecx
    incl    %ecx

    # v_iter = k / 2, tail = k % 2
    movl    %ecx, %edx
    andl    $1, %edx         # edx = tail
    shrq    $1, %rcx         # rcx = v_iter (number of 2-double vectors)

    # Inner loop pointers
    movq    %r8, %r11        # r11 = L current position in this row
    movq    %r13, %r9        # r9 = x current position (always starts at x[0])

    pxor    %xmm0, %xmm0     # Zero accumulator

    # Vector loop: process pairs
    testq   %rcx, %rcx
    jz      .L_skip_vector

.L_vec_loop:
    movupd  %xmm2, (%r11)
    movupd  %xmm3, (%r9)
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $16, %r11
    addq    $16, %r9
    decq    %rcx
    jnz     .L_vec_loop

.L_skip_vector:
    # Scalar tail
    testl   %edx, %edx
    jz      .L_finish_row

    movsd   %xmm2, (%r11)
    mulsd   (%r9), %xmm2
    addsd   %xmm2, %xmm0

.L_finish_row:
    # Horizontal sum of xmm0 (two doubles)
    movhlps %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)

    # Update pointers for next row
    addq    $8, %r10         # y[i+1]
    addq    %rbx, %r8        # L next row
    incl    %eax

    cmpq    %rdi, %rax
    jl      .L_outer_loop

    popq    %r13
    popq    %r12
    popq    %rbx
    ret

	.size trmv, .-trmv
