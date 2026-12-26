.globl atax
atax:
    # Arguments (System V x86-64 calling convention):
    # rdi = m (number of rows)
    # rsi = n (number of columns)
    # rdx = A (m x n matrix, row-major)
    # rcx = x (n elements)
    # r8 = y (n elements, output)
    # r9 = tmp (m elements, scratch)
    
    push r12
    
    mov r12, r9  # r12 = tmp pointer
    
    # Initialize y to 0
    xor r10, r10  # j = 0
    pxor xmm0, xmm0  # xmm0 = 0.0
    
init_y:
    cmp r10, rsi
    jge init_y_done
    movsd [r8 + r10*8], xmm0
    add r10, 1
    jmp init_y
    
init_y_done:
    
    # Main loop: for i from 0 to m-1
    xor r10, r10  # i = 0
    
row_loop:
    cmp r10, rdi
    jge row_loop_done
    
    # Compute tmp[i] = sum_j A[i][j] * x[j]
    pxor xmm0, xmm0  # sum = 0.0
    xor r11, r11  # j = 0
    
sum_loop:
    cmp r11, rsi
    jge sum_done
    
    # Compute offset for A[i*n + j]
    mov rax, r10
    imul rax, rsi
    add rax, r11
    
    movsd xmm1, [rdx + rax*8]  # A[i][j]
    movsd xmm2, [rcx + r11*8]  # x[j]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    add r11, 1
    jmp sum_loop
    
sum_done:
    # Store tmp[i]
    movsd [r12 + r10*8], xmm0
    
    # Update y: for each column j, y[j] += A[i][j] * tmp[i]
    xor r11, r11  # j = 0
    
update_loop:
    cmp r11, rsi
    jge update_done
    
    # Compute offset for A[i*n + j]
    mov rax, r10
    imul rax, rsi
    add rax, r11
    
    movsd xmm1, [rdx + rax*8]   # A[i][j]
    movsd xmm2, [r12 + r10*8]   # tmp[i]
    mulsd xmm1, xmm2
    movsd xmm3, [r8 + r11*8]    # y[j]
    addsd xmm3, xmm1
    movsd [r8 + r11*8], xmm3
    
    add r11, 1
    jmp update_loop
    
update_done:
    
    add r10, 1
    jmp row_loop
    
row_loop_done:
    
    pop r12
    ret
