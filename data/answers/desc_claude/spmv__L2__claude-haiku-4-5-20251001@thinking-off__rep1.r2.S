.globl spmv

spmv:
    # Arguments (System V calling convention):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # rsp+8 = y (on stack after return address)

    # Get y from stack BEFORE pushing anything else
    mov 8(%rsp), %r10           # r10 = y (from stack, after return address)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r11 will be row counter
    xor %r11, %r11              # r11 = 0 (current row)
    
    # Main loop over rows
.L_row_loop:
    cmp %r11, %rdi              # Compare current row with nrows
    jge .L_done                  # If r11 >= nrows, we're done
    
    # Get rowptr[r11] and rowptr[r11+1]
    mov (%rdx, %r11, 8), %r12   # r12 = rowptr[r11] (start index)
    mov 8(%rdx, %r11, 8), %r13  # r13 = rowptr[r11+1] (end index)
    
    # Initialize y[r11] = 0.0
    xorpd %xmm0, %xmm0          # xmm0 = 0.0
    movsd %xmm0, (%r10, %r11, 8)
    
    # Check if row is empty
    cmp %r12, %r13
    jle .L_next_row             # If rowptr[r11+1] <= rowptr[r11], row is empty
    
    # Inner loop over nonzeros in row r11
    # r12 points to current nonzero index, r13 is the end
    # Accumulate dot product
    xorpd %xmm1, %xmm1          # xmm1 = accumulator = 0.0
    
.L_nnz_loop:
    cmp %r12, %r13
    jle .L_nnz_done
    
    # Get col index and value
    mov (%rcx, %r12, 8), %r14   # r14 = col[r12]
    movsd (%r8, %r12, 8), %xmm2 # xmm2 = val[r12]
    
    # Get x[col[r12]]
    movsd (%r9, %r14, 8), %xmm3 # xmm3 = x[r14]
    
    # Multiply and add to accumulator
    mulsd %xmm3, %xmm2          # xmm2 = val[r12] * x[col[r12]]
    addsd %xmm2, %xmm1          # xmm1 += xmm2
    
    # Next nonzero
    inc %r12
    jmp .L_nnz_loop
    
.L_nnz_done:
    # Store result in y[r11]
    movsd %xmm1, (%r10, %r11, 8)
    
.L_next_row:
    inc %r11                    # Move to next row
    jmp .L_row_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
