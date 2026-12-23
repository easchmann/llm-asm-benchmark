.section .text
.align 16
.globl spmv
.type spmv, @function
spmv:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # [rsp+8] = y
    
    mov r10, [rsp+8]        # r10 = y pointer
    test rdi, rdi           # if nrows == 0
    jz .L_return
    xor r11, r11            # r11 = row index i
    
.L_row_loop:
    cmp r11, rdi
    jge .L_return
    
    xorpd xmm0, xmm0        # xmm0 = 0.0 (accumulator for y[i])
    
    # Load rowptr[i] and rowptr[i+1]
    mov r12, [rdx + r11*8]
    mov r13, [rdx + r11*8 + 8]
    
    # Check if row is empty
    cmp r12, r13
    jge .L_store_result
    
.L_col_loop:
    # Loop over nonzeros in row i
    cmp r12, r13
    jge .L_store_result
    
    # Load col[j] where j = r12
    mov r14, [rcx + r12*8]
    
    # Load val[j]
    movsd xmm1, [r8 + r12*8]
    
    # Load x[col[j]]
    movsd xmm2, [r9 + r14*8]
    
    # Multiply: val[j] * x[col[j]]
    mulsd xmm1, xmm2
    
    # Accumulate: y[i] += val[j] * x[col[j]]
    addsd xmm0, xmm1
    
    inc r12
    jmp .L_col_loop
    
.L_store_result:
    # Store y[i] = xmm0
    movsd [r10 + r11*8], xmm0
    
    # Move to next row
    inc r11
    jmp .L_row_loop
    
.L_return:
    ret
