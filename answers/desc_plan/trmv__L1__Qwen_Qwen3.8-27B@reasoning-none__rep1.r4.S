	.globl trmv
	.type trmv, @function

trmv:
    # Arguments (System V AMD64 ABI):
    # %rdi = n
    # %rsi = const double *L
    # %rdx = const double *x
    # %rcx = double *y

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r10
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10      # r10 = n
    movq    %r10, %r12
    salq    $3, %r12        # r12 = n * 8 (row stride in bytes)

    movq    %rsi, %r13      # r13 = L base
    movq    %rdx, %r14      # r14 = x base
    movq    %rcx, %r15      # r15 = y base

    movq    %r13, %r8       # r8 = current L row pointer
    xorl    %eax, %eax      # i = 0

.L_outer_loop:
    # k = i + 1
    movl    %eax, %ecx
    incl    %ecx

    # v_iter = k / 2, tail = k % 2
    movl    %ecx, %ebx
    andl    $1, %ebx         # ebx = tail (0 or 1)
    shrl    $1, %ecx         # ecx = v_iter (number of 2-double vectors)

    # Inner loop pointers
    movq    %r8, %r11        # r11 = current position in L row
    movq    %r14, %r9        # r9 = current position in x (starts at x base)

    pxor    %xmm0, %xmm0     # accumulator = 0

    # Vector Loop
    testl   %ecx, %ecx
    jz      .L_skip_vector

.L_vec_loop:
    movupd  %xmm2, (%r11)    # load 2 doubles from L
    movupd  %xmm3, (%r9)     # load 2 doubles from x
    mulpd   %xmm3, %xmm2     # element-wise multiply
    addpd   %xmm2, %xmm0     # accumulate
    addq    $16, %r11
    addq    $16, %r9
    decl    %ecx
    jnz     .L_vec_loop

.L_skip_vector:
    # Scalar Tail
    testl   %ebx, %ebx
    jz      .L_finish_row

    movsd   %xmm2, (%r11)    # load L[i][i]
    mulsd   (%r9), %xmm2     # multiply by x[i]
    addsd   %xmm2, %xmm0     # add to low lane of accumulator

.L_finish_row:
    # Horizontal sum: add the two lanes of xmm0
    movhlps %xmm1, %xmm0     # xmm1[low] = xmm0[high]
    addsd   %xmm1, %xmm0     # xmm0[low] = xmm0[low] + xmm0[high]
    movsd   %xmm0, (%r15)    # store result to y[i]

    # Update pointers for next row
    addq    $8, %r15         # y[i+1]
    addq    %r12, %r8        # next row in L
    incl    %eax             # i++
    cmpq    %r10, %rax
    jl      .L_outer_loop

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

	.size trmv, .-trmv
