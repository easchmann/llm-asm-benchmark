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

    # Arguments (System V AMD64 ABI):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr (const long*)
    # %rcx = col (const long*)
    # %r8  = val (const double*)
    # %r9  = x (const double*)
    # 7th arg (y, double*) is on the stack at [RSP + 48] after the 6 pushes.

    # At function entry (before pushes), y is at [RSP].
    # After 6 pushes, RSP has decreased by 48 bytes.
    # So y is now at [RSP + 48].
    movq 48(%rsp), %r14   # %r14 = y pointer

    # Save necessary values into callee-saved registers
    movq %rdx, %rbx       # %rbx = rowptr
    movq %rcx, %r12       # %r12 = col
    movq %r8,  %r13       # %r13 = val
    movq %r9,  %r15       # %r15 = x
    movq %rdi, %rbp       # %rbp = nrows

    # Initialize row index
    xorq %rax, %rax       # %rax = i = 0

.Louter_loop:
    cmpq %rbp, %rax
    jge  .Lend_outer

    # Load start = rowptr[i] and end = rowptr[i+1]
    # rowptr[i] is at rowptr + i*8
    # rowptr[i+1] is at rowptr + (i+1)*8
    leaq (%rbx,%rax,8), %rcx       # %rcx = &rowptr[i]
    movq (%rcx), %r11              # %r11 = start = rowptr[i]
    movq 8(%rcx), %r10             # %r10 = end = rowptr[i+1]

    # Initialize accumulator for y[i] to 0.0
    xorpd %xmm0, %xmm0

    # Set up inner loop counter: j = start
    movq %r11, %r8                  # %r8 = j

.Linner_loop:
    cmpq %r10, %r8
    jge  .Lnext_row

    # col_idx = col[j]
    leaq (%r12,%r8,8), %r9         # %r9 = &col[j]
    movq (%r9), %r11               # %r11 = col_idx

    # val_j = val[j]
    leaq (%r13,%r8,8), %r9         # %r9 = &val[j]
    movsd (%r9), %xmm1             # %xmm1 = val[j]

    # x_col = x[col_idx]
    leaq (%r15,%r11,8), %r9        # %r9 = &x[col_idx]
    movsd (%r9), %xmm2             # %xmm2 = x[col_idx]

    # contrib = val_j * x_col
    mulsd %xmm2, %xmm1             # %xmm1 = val[j] * x[col_idx]

    # Accumulate into y[i]
    addsd %xmm1, %xmm0             # %xmm0 += contrib

    # Increment j
    incq %r8
    jmp  .Linner_loop

.Lnext_row:
    # Store y[i]
    leaq (%r14,%rax,8), %rcx       # %rcx = &y[i]
    movsd %xmm0, (%rcx)

    # Increment row index
    incq %rax
    jmp  .Louter_loop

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
