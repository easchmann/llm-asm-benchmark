.globl spmv
.text
spmv:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # rsp+8 = y

    # Load y pointer from stack
    movq 8(%rsp), %r10
    
    # Save col pointer in a callee-saved register
    movq %rcx, %r12
    
    # Check if nrows <= 0
    testq %rdi, %rdi
    jle .Lend
    
    # Initialize row counter
    xorq %r11, %r11        # r11 = i (current row)
    
.Lrow_loop:
    cmpq %rdi, %r11
    jge .Lend
    
    # Get start and end indices for row i
    movq (%rdx,%r11,8), %rax      # rax = rowptr[i]
    movq 8(%rdx,%r11,8), %rbx     # rbx = rowptr[i+1]
    
    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0
    
    # Check if row is empty
    cmpq %rbx, %rax
    jge .Lrow_end
    
    # k = rowptr[i], process nonzeros
.Lnnz_loop:
    cmpq %rbx, %rax
    jge .Lrow_end
    
    # Load col[k]
    movq (%r12,%rax,8), %rcx
    
    # Load val[k]
    movsd (%r8,%rax,8), %xmm1
    
    # Load x[col[k]]
    movsd (%r9,%rcx,8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Move to next nonzero
    incq %rax
    jmp .Lnnz_loop
    
.Lrow_end:
    # Store y[i] = sum
    movsd %xmm0, (%r10,%r11,8)
    
    # Move to next row
    incq %r11
    jmp .Lrow_loop
    
.Lend:
    ret
