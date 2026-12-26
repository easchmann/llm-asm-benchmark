	.text
	.globl spmv
	.type spmv, @function

spmv:
    # System V calling convention:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # [rsp+8] = y

    # Save callee-saved registers
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    # Set up base registers
    movq %rdi, %r12      # r12 = nrows
    movq %rsi, %r13      # r13 = ncols
    movq %rdx, %r14      # r14 = rowptr
    movq %rcx, %r15      # r15 = col
    movq %r8, %r10       # r10 = val
    movq %r9, %r11       # r11 = x

    # y is at [rsp + 8] on entry. After pushing 7 registers (56 bytes),
    # the original rsp+8 is now at rsp+8+56 = rsp+64
    movq 64(%rsp), %rbp  # rbp = y

    # Loop over each row
    xorq %rax, %rax      # rax = i (row index), start at 0

    testq %r12, %r12
    jle .done

.row_loop:
    # rowptr[i] and rowptr[i+1]
    leaq 0(%r14, %rax, 8), %rcx   # rcx = &rowptr[i]
    movq (%rcx), %r10             # r10 = rowptr[i]
    movq 8(%rcx), %r11            # r11 = rowptr[i+1]

    # y[i] = 0.0
    xorpd %xmm0, %xmm0
    movlpd %xmm0, 0(%rbp, %rax, 8)  # y[i] = 0.0

    # Loop over nonzeros in this row: j from r10 to r11-1
    cmpq %r10, %r11
    je .next_row

    .inner_loop:
    # col[j]
    movq 0(%r15, %r10, 8), %r12      # r12 = col[j]
    # val[j]
    movlpd 0(%r10, %r10, 8), %xmm1   # xmm1 = val[j]
    # x[col[j]]
    movlpd 0(%r11, %r12, 8), %xmm2   # xmm2 = x[col[j]]
    mulsd %xmm2, %xmm1               # xmm1 = val[j] * x[col[j]]
    # y[i] += xmm1
    movlpd 0(%rbp, %rax, 8), %xmm3
    addsd %xmm1, %xmm3
    movlpd %xmm3, 0(%rbp, %rax, 8)

    incq %r10
    cmpq %r10, %r11
    jne .inner_loop

    .next_row:
    incq %rax
    cmpq %rax, %r12
    jne .row_loop

    .done:
    # Restore callee-saved registers
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp

    ret

	.size spmv, .-spmv
