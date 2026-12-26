.globl spmv
.text
.align 16
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # rsp+8 = y (passed on stack after return address)

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Get y from stack
    mov 32(%rbp), %r10        # r10 = y pointer
    
    # r11 = current row index
    xor %r11, %r11            # i = 0
    
    # Main loop over rows
.L_row_loop:
    cmp %rdi, %r11            # if i >= nrows, exit
    jge .L_row_loop_end
    
    # Get row start and end indices
    mov %r11, %rax
    mov (%rdx, %rax, 8), %r12 # r12 = rowptr[i]
    mov 8(%rdx, %rax, 8), %r13 # r13 = rowptr[i+1]
    
    # Initialize accumulator for y[i]
    xorpd %xmm0, %xmm0        # sum = 0.0
    
    # Loop over nonzeros in row i
    mov %r12, %r14            # k = rowptr[i]
    
.L_nnz_loop:
    cmp %r13, %r14            # if k >= rowptr[i+1], done with row
    jge .L_nnz_loop_end
    
    # Get column index: col[k]
    mov (%rcx, %r14, 8), %rax # rax = col[k]
    
    # Load val[k] and x[col[k]]
    movsd (%r8, %r14, 8), %xmm1 # xmm1 = val[k]
    movsd (%r9, %rax, 8), %xmm2 # xmm2 = x[col[k]]
    
    # Multiply and add to sum
    mulsd %xmm2, %xmm1        # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0        # sum += val[k] * x[col[k]]
    
    # Increment k
    inc %r14
    jmp .L_nnz_loop
    
.L_nnz_loop_end:
    # Store y[i] = sum
    movsd %xmm0, (%r10, %r11, 8)
    
    # Increment row index
    inc %r11
    jmp .L_row_loop
    
.L_row_loop_end:
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
