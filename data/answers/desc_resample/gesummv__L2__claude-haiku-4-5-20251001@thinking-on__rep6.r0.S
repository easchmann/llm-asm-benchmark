.text
.globl gesummv
gesummv:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements/dimension)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A (pointer to n x n matrix, row-major)
    # rdx = B (pointer to n x n matrix, row-major)
    # rcx = tmp (pointer to n-element vector, scratch)
    # r8 = x (pointer to n-element vector, input)
    # r9 = y (pointer to n-element vector, output)
    
    # Quick check for n > 0
    test rdi, rdi
    jle .exit
    
    # Phase 1: Compute tmp = A * x
    xor r10, r10            # i = 0 (row counter)
    
.loop_A_rows:
    cmp r10, rdi
    jge .loop_y_start
    
    xorpd xmm2, xmm2       # Accumulator for tmp[i] = 0.0
    xor r11, r11            # j = 0 (column counter)
    
.loop_A_cols:
    cmp r11, rdi
    jge .store_tmp
    
    # Calculate index i*n + j for A
    mov rax, r10
    imul rax, rdi           # rax = i*n
    add rax, r11            # rax = i*n + j
    
    # Load A[i*n + j] and x[j], multiply and accumulate
    movsd xmm3, [rsi + rax*8]   # xmm3 = A[i*n + j]
    movsd xmm4, [r8 + r11*8]    # xmm4 = x[j]
    mulsd xmm3, xmm4            # xmm3 = A[i*n + j] * x[j]
    addsd xmm2, xmm3            # tmp[i] += product
    
    inc r11
    jmp .loop_A_cols
    
.store_tmp:
    movsd [rcx + r10*8], xmm2   # Store tmp[i]
    inc r10
    jmp .loop_A_rows
    
.loop_y_start:
    xor r10, r10            # i = 0 (row counter for y)
    
.loop_y_rows:
    cmp r10, rdi
    jge .exit
    
    # Compute y[i] = alpha * tmp[i] + beta * (B*x)[i]
    
    # Load and scale alpha * tmp[i]
    movsd xmm2, [rcx + r10*8]   # xmm2 = tmp[i]
    mulsd xmm2, xmm0           # xmm2 = alpha * tmp[i]
    
    # Compute beta * (B*x)[i]
    xorpd xmm3, xmm3           # Accumulator for (B*x)[i] = 0.0
    xor r11, r11                # j = 0 (column counter)
    
.loop_B_cols:
    cmp r11, rdi
    jge .final_add
    
    # Calculate index i*n + j for B
    mov rax, r10
    imul rax, rdi           # rax = i*n
    add rax, r11            # rax = i*n + j
    
    # Load B[i*n + j] and x[j], multiply and accumulate
    movsd xmm4, [rdx + rax*8]   # xmm4 = B[i*n + j]
    movsd xmm5, [r8 + r11*8]    # xmm5 = x[j]
    mulsd xmm4, xmm5            # xmm4 = B[i*n + j] * x[j]
    addsd xmm3, xmm4            # (B*x)[i] += product
    
    inc r11
    jmp .loop_B_cols
    
.final_add:
    mulsd xmm3, xmm1           # xmm3 = beta * (B*x)[i]
    addsd xmm2, xmm3           # xmm2 = alpha*tmp[i] + beta*(B*x)[i]
    
    # Store y[i]
    movsd [r9 + r10*8], xmm2
    
    inc r10
    jmp .loop_y_rows
    
.exit:
    ret
