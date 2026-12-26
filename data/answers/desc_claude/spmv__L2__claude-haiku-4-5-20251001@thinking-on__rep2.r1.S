.globl spmv
.text
spmv:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    
    # Arguments:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rbp+16] = y (7th argument)
    
    mov 16(%rbp), %r10      # r10 = y pointer
    
    xor %r11, %r11         # r11 = i (row counter)
    
.loop_rows:
    cmp %rdi, %r11
    jge .done
    
    # Get rowptr[i] and rowptr[i+1]
    mov (%rdx, %r11, 8), %r12    # r12 = rowptr[i]
    mov 8(%rdx, %r11, 8), %r13   # r13 = rowptr[i+1]
    
    # Initialize accumulator for y[i] to 0.0
    xorpd %xmm0, %xmm0
    
    # Check if row is empty (rowptr[i] >= rowptr[i+1])
    cmp %r13, %r12
    jge .store_result
    
.loop_cols:
    # Load col[j]
    mov (%rcx, %r12, 8), %r14    # r14 = col[j]
    
    # Load val[j]
    movsd (%r8, %r12, 8), %xmm1
    
    # Load x[col[j]]
    movsd (%r9, %r14, 8), %xmm2
    
    # Accumulate: y[i] += val[j] * x[col[j]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Move to next non-zero in the row
    inc %r12
    
    # Check if j < rowptr[i+1]
    cmp %r13, %r12
    jl .loop_cols
    
.store_result:
    # Store y[i] = accumulated sum
    movsd %xmm0, (%r10, %r11, 8)
    
    # Move to next row
    inc %r11
    jmp .loop_rows
    
.done:
    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
