.globl spmv
.type spmv, @function
spmv:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rbp + 16] = y (7th argument on stack)
    
    mov 16(%rbp), %r10      # r10 = pointer to y
    
    test %rdi, %rdi         # Check if nrows == 0
    jz .done
    
    xor %r11, %r11          # r11 = i (row counter)
    
.row_loop:
    # Load rowptr[i] and rowptr[i+1]
    mov (%rdx, %r11, 8), %r12      # r12 = rowptr[i]
    mov 8(%rdx, %r11, 8), %r13     # r13 = rowptr[i+1]
    
    # Initialize accumulator for y[i]
    xorpd %xmm0, %xmm0             # xmm0 = 0.0
    
    # Check if row is empty
    cmp %r13, %r12
    jge .store_result
    
.col_loop:
    # Load col[j] and val[j]
    mov (%rcx, %r12, 8), %rax      # rax = col[j]
    movsd (%r8, %r12, 8), %xmm1    # xmm1 = val[j]
    
    # Compute val[j] * x[col[j]]
    mulsd (%r9, %rax, 8), %xmm1    # xmm1 *= x[col[j]]
    
    # Add to accumulator
    addsd %xmm1, %xmm0             # xmm0 += val[j] * x[col[j]]
    
    # Move to next nonzero
    inc %r12
    cmp %r13, %r12
    jl .col_loop
    
.store_result:
    # Store y[i]
    movsd %xmm0, (%r10, %r11, 8)
    
    # Move to next row
    inc %r11
    cmp %rdi, %r11
    jl .row_loop
    
.done:
    pop %r13
    pop %r12
    pop %rbp
    ret
