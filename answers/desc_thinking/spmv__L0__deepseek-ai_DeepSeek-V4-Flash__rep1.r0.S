.text
.globl spmv
spmv:
    # Input:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # stack: y (at rbp+16)

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp                  # align stack

    mov 16(%rbp), %r10            # r10 = y

    mov %rdi, %r11                # r11 = i (row counter)
    xor %r12, %r12                # r12 = current row index (i)
    mov (%rdx), %r13              # r13 = rowptr[0] (start of first row)

    # Main loop over rows
.Lrow_loop:
    cmp %r11, %r12                # while (i < nrows)
    jge .Ldone

    mov 8(%rdx, %r12, 8), %r14    # r14 = rowptr[i+1]
    cmp %r13, %r14                # if empty row
    je .Lempty_row

    # Process nonempty row: y[i] = sum(val[k]*x[col[k]]) for k in [rowptr[i], rowptr[i+1])
    mov %r13, %r15                # r15 = k = rowptr[i]
    xorpd %xmm0, %xmm0            # Accumulator y[i] = 0.0

    # Loop over nonzeros in the row
.Lnnz_loop:
    cmp %r14, %r15                # while (k < rowptr[i+1])
    jge .Lstore

    # Load val[k]
    movsd (%r8, %r15, 8), %xmm1   # xmm1 = val[k]

    # Load col[k]
    mov (%rcx, %r15, 8), %rax     # rax = col[k]

    # Load x[col[k]]
    movsd (%r9, %rax, 8), %xmm2   # xmm2 = x[col[k]]

    # Multiply and add
    mulsd %xmm2, %xmm1            # xmm1 = val[k]*x[col[k]]
    addsd %xmm1, %xmm0            # acc += val[k]*x[col[k]]

    inc %r15                      # k++
    jmp .Lnnz_loop

.Lstore:
    movsd %xmm0, (%r10, %r12, 8)  # y[i] = acc
    jmp .Lnext_row

.Lempty_row:
    xorps %xmm0, %xmm0
    movsd %xmm0, (%r10, %r12, 8)  # y[i] = 0.0

.Lnext_row:
    mov %r14, %r13                # rowptr_prev = rowptr[i+1]
    inc %r12                      # i++
    jmp .Lrow_loop

.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
