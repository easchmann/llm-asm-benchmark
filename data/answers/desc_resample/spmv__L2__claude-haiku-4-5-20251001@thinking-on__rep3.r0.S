.globl spmv
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi: nrows
    # rsi: ncols (not used)
    # rdx: rowptr (const long *)
    # rcx: col (const long *)
    # r8: val (const double *)
    # r9: x (const double *)
    # [rsp+8]: y (double *) - 7th argument on stack
    
    mov rax, [rsp+8]       # rax = y
    xor r10, r10           # i = 0
    
.L_row_loop:
    cmp r10, rdi           # if i >= nrows
    jge .L_row_end
    
    # Get start and end indices for row i
    mov r11, [rdx + r10*8]        # r11 = rowptr[i]
    mov r12, [rdx + r10*8 + 8]    # r12 = rowptr[i+1]
    
    xorpd xmm0, xmm0              # sum = 0.0 (accumulator for y[i])
    
    mov r13, r11                  # j = rowptr[i]
    
.L_nonzero_loop:
    cmp r13, r12                  # if j >= rowptr[i+1]
    jge .L_nonzero_end
    
    # Fetch col[j] (column index)
    mov r14, [rcx + r13*8]        # r14 = col[j]
    
    # Fetch val[j]
    movsd xmm1, [r8 + r13*8]      # xmm1 = val[j]
    
    # Fetch x[col[j]]
    movsd xmm2, [r9 + r14*8]      # xmm2 = x[col[j]]
    
    # Accumulate: sum += val[j] * x[col[j]]
    mulsd xmm1, xmm2              # xmm1 = val[j] * x[col[j]]
    addsd xmm0, xmm1              # sum += xmm1
    
    inc r13                       # j++
    jmp .L_nonzero_loop
    
.L_nonzero_end:
    # Store y[i] = sum
    movsd [rax + r10*8], xmm0
    
    inc r10                       # i++
    jmp .L_row_loop
    
.L_row_end:
    ret
