.globl spmv
spmv:
    push rbx
    push r12
    
    # Load y pointer from stack
    # After pushes: [rsp] = r12, [rsp+8] = rbx, [rsp+16] = return address, [rsp+24] = y
    mov r10, [rsp + 24]
    
    # Initialize row counter i = 0
    xor r11, r11
    
loop_rows:
    cmp r11, rdi         # if (i >= nrows) break
    jge end_rows
    
    # Load rowptr[i] and rowptr[i+1]
    mov rax, [rdx + r11*8]       # rax = rowptr[i]
    mov rbx, [rdx + r11*8 + 8]   # rbx = rowptr[i+1]
    
    # Initialize sum to 0.0
    xorpd xmm0, xmm0
    
    # Initialize nonzero counter k = rowptr[i]
    mov r12, rax
    
loop_nnz:
    cmp r12, rbx         # if (k >= rowptr[i+1]) break
    jge end_nnz
    
    # Load col[k]
    mov rax, [rcx + r12*8]
    
    # Load val[k]
    movsd xmm1, [r8 + r12*8]
    
    # Load x[col[k]]
    movsd xmm2, [r9 + rax*8]
    
    # Multiply val[k] * x[col[k]]
    mulsd xmm1, xmm2
    
    # Add to sum: sum += val[k] * x[col[k]]
    addsd xmm0, xmm1
    
    # Increment k
    inc r12
    jmp loop_nnz
    
end_nnz:
    # Store y[i] = sum
    movsd [r10 + r11*8], xmm0
    
    # Increment i
    inc r11
    jmp loop_rows
    
end_rows:
    pop r12
    pop rbx
    ret
