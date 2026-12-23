.globl atax

.text
atax:
    # Arguments:
    # rdi = m (rows)
    # rsi = n (cols)
    # rdx = A (m x n matrix, row-major)
    # rcx = x (n elements)
    # r8 = y (n elements, output)
    # r9 = tmp (m elements, scratch)
    
    # Step 1: tmp = A * x (m elements)
    # Step 2: y = A^T * tmp (n elements)
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    
    mov r12, rdi        # r12 = m
    mov r13, rsi        # r13 = n
    mov r14, rdx        # r14 = A
    mov r15, rcx        # r15 = x
    
    # Step 1: Compute tmp = A * x
    # tmp[i] = sum(A[i,j] * x[j] for j in 0..n-1)
    
    xor r10, r10        # r10 = i (row index for tmp)
    
.loop_tmp_rows:
    cmp r10, r12
    jge .tmp_done
    
    # Compute tmp[i] for row i
    xorpd xmm0, xmm0   # xmm0 = 0.0 (accumulator for tmp[i])
    xor r11, r11        # r11 = j (column index)
    
.loop_tmp_cols:
    cmp r11, r13
    jge .tmp_row_done
    
    # Load A[i*n + j]
    mov rax, r10
    imul rax, r13
    add rax, r11
    movsd xmm1, [r14 + rax*8]  # xmm1 = A[i*n + j]
    
    # Load x[j]
    movsd xmm2, [r15 + r11*8]   # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .loop_tmp_cols
    
.tmp_row_done:
    # Store tmp[i]
    movsd [r9 + r10*8], xmm0
    inc r10
    jmp .loop_tmp_rows
    
.tmp_done:
    # Step 2: Compute y = A^T * tmp
    # y[j] = sum(A[i,j] * tmp[i] for i in 0..m-1)
    
    xor r10, r10        # r10 = j (column index for y)
    
.loop_y_cols:
    cmp r10, r13
    jge .y_done
    
    # Compute y[j] for column j
    xorpd xmm0, xmm0   # xmm0 = 0.0 (accumulator for y[j])
    xor r11, r11        # r11 = i (row index)
    
.loop_y_rows:
    cmp r11, r12
    jge .y_col_done
    
    # Load A[i*n + j]
    mov rax, r11
    imul rax, r13
    add rax, r10
    movsd xmm1, [r14 + rax*8]   # xmm1 = A[i*n + j]
    
    # Load tmp[i]
    movsd xmm2, [r9 + r11*8]    # xmm2 = tmp[i]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .loop_y_rows
    
.y_col_done:
    # Store y[j]
    movsd [r8 + r10*8], xmm0
    inc r10
    jmp .loop_y_cols
    
.y_done:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
