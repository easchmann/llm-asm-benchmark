.globl spmv
spmv:
    # Arguments in System V x86-64 calling convention:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y (after return address at [rsp])
    
    xor rax, rax        # i = 0
    test rdi, rdi       # check if nrows <= 0
    jle .done
    
    mov r10, [rsp + 8]  # r10 = y pointer
    
.outer_loop:
    # Load rowptr[i] and rowptr[i+1]
    mov r11, [rdx + rax*8]      # r11 = rowptr[i]
    mov r12, [rdx + rax*8 + 8]  # r12 = rowptr[i+1]
    
    # Initialize accumulator s = 0.0
    xorpd xmm0, xmm0
    
    # Check if row is empty
    cmp r11, r12
    jge .store_result
    
.inner_loop:
    # Load col[k]
    mov r13, [rcx + r11*8]
    
    # Load val[k] and x[col[k]]
    movsd xmm1, [r8 + r11*8]    # xmm1 = val[k]
    movsd xmm2, [r9 + r13*8]    # xmm2 = x[col[k]]
    
    # Accumulate: s += val[k] * x[col[k]]
    mulsd xmm2, xmm1
    addsd xmm0, xmm2
    
    # Increment k and check loop condition
    inc r11
    cmp r11, r12
    jl .inner_loop
    
.store_result:
    # Store s in y[i]
    movsd [r10 + rax*8], xmm0
    
    # Increment i and check loop condition
    inc rax
    cmp rax, rdi
    jl .outer_loop
    
.done:
    ret
