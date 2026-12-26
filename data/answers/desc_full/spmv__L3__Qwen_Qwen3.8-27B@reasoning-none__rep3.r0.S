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

    # y is at [rsp + 8 + 8*6] = [rsp + 56]
    # But we've pushed 7 registers, so rsp has moved down by 56 bytes from entry.
    # At entry, y was at [rsp+8]. After pushing 7 regs (56 bytes), y is at [rsp+56].
    movq 56(%rsp), %rbp  # rbp = y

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
    # rbp = y, i = rax
    movq %rax, %rcx
    mulq $8, %rcx
    movq %rcx, %r12               # r12 = i * 8
    movlpd %xmm0, 0(%rbp, %r12)  # y[i] = 0.0 (store low 8 bytes)

    # Loop over nonzeros in this row: j from r10 to r11-1
    cmpq %r10, %r11
    je .next_row

    .inner_loop:
    # col[j] and val[j]
    movq %r10, %rcx
    mulq $8, %rcx
    movq 0(%r15, %rcx), %r12      # r12 = col[j]
    # val[j]
    movlpd 0(%r10, %rcx), %xmm1   # xmm1 = val[j]
    # x[col[j]]
    movq %r12, %rcx
    mulq $8, %rcx
    movlpd 0(%r11, %rcx), %xmm2   # xmm2 = x[col[j]]
    mulsd %xmm2, %xmm1            # xmm1 = val[j] * x[col[j]]
    # y[i] += xmm1
    movq %rax, %rcx
    mulq $8, %rcx
    movlpd %xmm1, 0(%rbp, %rcx)   # save y[i] to xmm3? No, load add store
    # Actually: load y[i], add, store back
    movlpd 0(%rbp, %rcx), %xmm3
    addsd %xmm1, %xmm3
    movlpd %xmm3, 0(%rbp, %rcx)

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
