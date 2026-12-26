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
    # 8(%rbp) = y

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # y pointer from stack (at 16(%rbp) after push %rbp)
    mov 16(%rbp), %r10    # r10 = y

    # Loop over rows
    xor %r11, %r11        # row index = 0
.row_loop:
    cmp %rdi, %r11        # if row >= nrows, done
    jge .done

    # Load rowptr[i] and rowptr[i+1]
    mov (%rdx,%r11,8), %r12   # r12 = rowptr[row]
    mov 8(%rdx,%r11,8), %r13  # r13 = rowptr[row+1]

    # Initialize sum = 0.0
    vxorpd %xmm0, %xmm0, %xmm0   # accumulator (scalar)

    # Process all elements in this row
    mov %r12, %r14        # r14 = current index
    cmp %r13, %r14
    jge .store_result

.row_element_loop:
    mov (%rcx,%r14,8), %rax    # column index
    movsd (%r9,%rax,8), %xmm1  # x[col]
    movsd (%r8,%r14,8), %xmm2  # val
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    inc %r14
    cmp %r13, %r14
    jl .row_element_loop

.store_result:
    # Store sum to y[row]
    vmovsd %xmm0, (%r10,%r11,8)

    inc %r11
    jmp .row_loop

.done:
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spmv, .-spmv
