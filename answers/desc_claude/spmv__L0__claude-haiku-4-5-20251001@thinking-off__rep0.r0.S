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
    mov r10, [rsp + 8]
    
    # Save col pointer in a callee-saved register
    mov r12, rcx
    
    # Check if nrows <= 0
    test rdi, rdi
    jle .Lend
    
    # Initialize row counter
    xor r11, r11        # r11 = i (current row)
    
.Lrow_loop:
    cmp r11, rdi
    jge .Lend
    
    # Get start and end indices for row i
    mov rax, [rdx + r11*8]      # rax = rowptr[i]
    mov rbx, [rdx + r11*8 + 8]  # rbx = rowptr[i+1]
    
    # Initialize sum to 0.0
    xorpd xmm0, xmm0
    
    # Check if row is empty
    cmp rax, rbx
    jge .Lrow_end
    
    # k = rowptr[i], process nonzeros
.Lnnz_loop:
    cmp rax, rbx
    jge .Lrow_end
    
    # Load col[k]
    mov rcx, [r12 + rax*8]
    
    # Load val[k]
    movsd xmm1, [r8 + rax*8]
    
    # Load x[col[k]]
    movsd xmm2, [r9 + rcx*8]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    # Move to next nonzero
    inc rax
    jmp .Lnnz_loop
    
.Lrow_end:
    # Store y[i] = sum
    movsd [r10 + r11*8], xmm0
    
    # Move to next row
    inc r11
    jmp .Lrow_loop
    
.Lend:
    ret
