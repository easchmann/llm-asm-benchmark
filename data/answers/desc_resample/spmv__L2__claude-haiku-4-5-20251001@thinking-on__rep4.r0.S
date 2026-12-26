.globl spmv
.type spmv, @function
spmv:
    # System V AMD64 ABI arguments:
    # rdi = nrows (long)
    # rsi = ncols (long) - not directly used
    # rdx = rowptr (long*)
    # rcx = col (long*)
    # r8 = val (double*)
    # r9 = x (double*)
    # [rsp+8] = y (double*) - 7th argument on stack

    # Set up stack frame with frame pointer
    push %rbp
    mov %rsp, %rbp

    # Save callee-saved registers we'll use
    push %rbx
    push %r12

    # Retrieve y pointer from stack argument
    # After push %rbp, y is at [rbp+16]
    mov 16(%rbp), %r10

    # Save arguments in callee-saved registers
    mov %rdi, %r12      # r12 = nrows
    mov %rdx, %rbx      # rbx = rowptr

    # Initialize outer loop counter
    xor %rax, %rax      # i = 0

row_loop:
    # Check if we've processed all rows
    cmp %rax, %r12
    jle row_done

    # Initialize y[i] = 0.0
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r10, %rax, 8)

    # Get start and end indices for row i
    mov (%rbx, %rax, 8), %rsi       # rsi = rowptr[i]
    mov 8(%rbx, %rax, 8), %r11      # r11 = rowptr[i+1]

    # Check if row is empty (rowptr[i] == rowptr[i+1])
    cmp %rsi, %r11
    jle next_row

inner_loop:
    # Check if we've processed all nonzeros in this row
    cmp %rsi, %r11
    jle inner_done

    # Load column index: col[j]
    mov (%rcx, %rsi, 8), %rdx

    # Load value: val[j]
    movsd (%r8, %rsi, 8), %xmm0

    # Load x[col[j]]
    movsd (%r9, %rdx, 8), %xmm1

    # Compute val[j] * x[col[j]]
    mulsd %xmm1, %xmm0

    # Load current accumulator y[i]
    movsd (%r10, %rax, 8), %xmm2

    # Accumulate: y[i] += val[j] * x[col[j]]
    addsd %xmm0, %xmm2

    # Store result back to y[i]
    movsd %xmm2, (%r10, %rax, 8)

    # Move to next nonzero
    inc %rsi
    jmp inner_loop

inner_done:
next_row:
    # Move to next row
    inc %rax
    jmp row_loop

row_done:
    # Restore callee-saved registers
    pop %r12
    pop %rbx
    pop %rbp
    ret
