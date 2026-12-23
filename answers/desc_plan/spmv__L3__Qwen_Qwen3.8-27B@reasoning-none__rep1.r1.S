    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Arguments:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8 = val
    # %r9 = x
    # y is on stack

    # At function entry, RSP points to the stack slot for y (the 7th arg).
    # After our 6 pushes, RSP has moved down by 48 bytes.
    # So y is at [RSP + 48]
    movq 48(%rsp), %r14  # %r14 = y pointer

    # Save pointers to rowptr, col, val, x, nrows into callee-saved registers
    movq %rdx, %rbx     # %rbx = rowptr
    movq %rcx, %r12     # %r12 = col
    movq %r8, %r13      # %r13 = val
    movq %r9, %r15      # %r15 = x
    movq %rdi, %rbp     # %rbp = nrows

    # Initialize loop counter
    xorq %rax, %rax     # %rax = i (row index), start at 0

    # Outer loop
outer_loop:
    cmpq %rbp, %rax
    jge .Lend_outer

    # Load start = rowptr[i]
    leaq (%rbx,%rax,8), %rcx
    movq (%rcx), %r11   # %r11 = start = rowptr[i]

    # Load end = rowptr[i+1]
    # (i+1)*8 = i*8 + 8
    leaq 8(%rbx,%rax,8), %rcx
    movq (%rcx), %r10   # %r10 = end = rowptr[i+1]

    # Compute y[i] address
    leaq (%r14,%rax,8), %rcx     # y + i*8

    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0   # xmm0 = 0.0

    # Inner loop: j from r11 (start) to r10 (end)
    movq %r11, %r8       # %r8 = j (inner loop counter)

inner_loop:
    cmpq %r10, %r8
    jge .Lnext_row

    # col_idx = col[j]
    # col is at %r12
    leaq (%r12,%r8,8), %r9
    movq (%r9), %r11     # %r11 = col_idx = col[j]

    # val_j = val[j]
    # val is at %r13
    leaq (%r13,%r8,8), %r9
    movsd (%r9), %xmm1   # xmm1 = val[j]

    # x_col = x[col_idx]
    # x is at %r15
    # col_idx is in %r11, each element is 8 bytes
    leaq (%r15,%r11,8), %r9
    movsd (%r9), %xmm2   # xmm2 = x[col_idx]

    # contrib = val_j * x_col
    mulsd %xmm2, %xmm1   # xmm1 = val[j] * x[col_idx]

    # y[i] += contrib
    addsd %xmm1, %xmm0   # xmm0 += contrib

    # Increment j
    incq %r8
    jmp inner_loop

.Lnext_row:
    # Store y[i] = accumulated value in xmm0
    movsd %xmm0, (%rcx)  # y[i] = xmm0

    # Increment i
    incq %rax
    jmp outer_loop

.Lend_outer:
    # Epilogue: restore callee-saved registers
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size spmv, .-spmv
