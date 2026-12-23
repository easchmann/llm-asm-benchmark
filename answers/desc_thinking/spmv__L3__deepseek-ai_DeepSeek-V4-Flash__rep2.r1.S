    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # stack: y at 8(%rsp)

    push   %rbp
    mov    %rsp, %rbp
    sub    $24, %rsp

    # Save callee-saved registers
    mov    %rbx, -8(%rbp)
    mov    %r12, -16(%rbp)
    mov    %r13, -24(%rbp)
    mov    %r14, -32(%rbp)
    mov    %r15, -40(%rbp)

    # Load y pointer from stack
    mov    16(%rbp), %r10        # y = 16(%rbp) because of pushed rbp + return address

    # Initialize row counter
    xor    %eax, %eax            # i = 0

.Lrow_loop:
    cmp    %rdi, %rax            # if (i >= nrows) done
    jge    .Ldone

    # Get row start and end
    mov    (%rdx,%rax,8), %r11   # start = rowptr[i]
    mov    8(%rdx,%rax,8), %r12  # end = rowptr[i+1]

    # Initialize sum to 0
    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0.0

    # Column index for scalar processing
    mov    %r11, %r13            # j = start

.Lcol_loop:
    cmp    %r12, %r13            # if (j >= end) done for this row
    jge    .Lstore_row

    # Load column index
    mov    (%rcx,%r13,8), %r14   # col_idx = col[j]

    # Load value and x[col_idx]
    vmovsd (%r8,%r13,8), %xmm1   # val_j
    vmovsd (%r9,%r14,8), %xmm2   # x[col_idx]

    # Multiply and add to sum
    vmulsd %xmm1, %xmm2, %xmm1   # val_j * x[col_idx]
    vaddsd %xmm1, %xmm0, %xmm0   # sum += val_j * x[col_idx]

    inc    %r13
    jmp    .Lcol_loop

.Lstore_row:
    # Store sum to y[i]
    vmovsd %xmm0, (%r10,%rax,8)

    inc    %rax
    jmp    .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    mov    -8(%rbp), %rbx
    mov    -16(%rbp), %r12
    mov    -24(%rbp), %r13
    mov    -32(%rbp), %r14
    mov    -40(%rbp), %r15

    mov    %rbp, %rsp
    pop    %rbp
    ret

    .size spmv, .-spmv
