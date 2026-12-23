.globl spmv
.type spmv, @function
spmv:
    push rbx
    
    # Arguments:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+16] = y (after push)
    
    mov rbx, [rsp + 16]  # rbx = y pointer
    
    # Check if nrows <= 0
    test rdi, rdi
    jle .Ldone
    
    xor r10, r10  # r10 = i (row counter)
    
.Lrow_loop:
    # Load rowptr[i] and rowptr[i+1]
    mov r11, [rdx + r10*8]      # r11 = rowptr[i]
    mov rax, [rdx + r10*8 + 8]  # rax = rowptr[i+1]
    
    # Initialize sum = 0.0
    xorpd xmm0, xmm0
    
    # Check if row is empty
    cmp r11, rax
    jge .Lrow_done
    
.Lnnz_loop:
    # k = r11 (index into col and val arrays)
    mov rsi, [rcx + r11*8]      # rsi = col[k]
    
    movsd xmm1, [r8 + r11*8]    # xmm1 = val[k]
    movsd xmm2, [r9 + rsi*8]    # xmm2 = x[col[k]]
    
    mulsd xmm1, xmm2            # xmm1 = val[k] * x[col[k]]
    addsd xmm0, xmm1            # sum += xmm1
    
    # Next non-zero
    inc r11
    cmp r11, rax
    jl .Lnnz_loop
    
.Lrow_done:
    # Store y[i] = sum
    movsd [rbx + r10*8], xmm0
    
    # Next row
    inc r10
    cmp r10, rdi
    jl .Lrow_loop
    
.Ldone:
    pop rbx
    ret
