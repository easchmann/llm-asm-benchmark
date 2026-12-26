.globl spmv
spmv:
    # Arguments (System V x86-64):
    # rdi = nrows
    # rsi = ncols (unused)
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y (7th argument)
    
    # Save callee-saved registers we'll use
    push r12
    push r13
    
    # Load y pointer from stack (now at rsp+24 after two pushes)
    mov r10, [rsp + 24]
    
    # Initialize outer loop counter i = 0
    xor r11, r11
    
.row_loop:
    # Check if i >= nrows
    cmp r11, rdi
    jge .done
    
    # Initialize accumulator s = 0.0
    pxor xmm0, xmm0
    
    # Load k_start = rowptr[i]
    mov rax, [rdx + r11*8]
    
    # Load k_end = rowptr[i+1]
    mov r12, [rdx + r11*8 + 8]
    
    # Check if row is empty: k_start >= k_end
    cmp rax, r12
    jge .store
    
.col_loop:
    # Load col[k]
    mov r13, [rcx + rax*8]
    
    # Load val[k]
    movsd xmm1, [r8 + rax*8]
    
    # Load x[col[k]]
    movsd xmm2, [r9 + r13*8]
    
    # Compute val[k] * x[col[k]]
    mulsd xmm1, xmm2
    
    # Accumulate: s += val[k] * x[col[k]]
    addsd xmm0, xmm1
    
    # Increment k
    inc rax
    
    # Continue if k < k_end
    cmp rax, r12
    jl .col_loop
    
.store:
    # Store y[i] = s
    movsd [r10 + r11*8], xmm0
    
    # Increment i
    inc r11
    
    # Next row
    jmp .row_loop
    
.done:
    pop r13
    pop r12
    ret
