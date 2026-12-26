.globl atax
atax:
    # rdi = m (rows), rsi = n (cols)
    # rdx = A (matrix), rcx = x (input), r8 = y (output), r9 = tmp
    
    # Initialize y to zeros
    xorpd xmm0, xmm0
    xor rax, rax
.L_init_y:
    cmp rax, rsi
    jge .L_init_y_done
    movsd [r8 + rax*8], xmm0
    add rax, 1
    jmp .L_init_y
    
.L_init_y_done:
    # Main loop over rows i
    xor r10, r10
    
.L_loop_i:
    cmp r10, rdi
    jge .L_loop_i_done
    
    # Compute tmp[i] = sum_j A[i][j] * x[j]
    xorpd xmm1, xmm1
    xor r11, r11
    
.L_loop_j_tmp:
    cmp r11, rsi
    jge .L_loop_j_tmp_done
    
    # Calculate index i*n + j
    mov rax, r10
    imul rax, rsi
    add rax, r11
    
    # Load A[i*n+j] and x[j], multiply and accumulate
    movsd xmm2, [rdx + rax*8]
    movsd xmm3, [rcx + r11*8]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    add r11, 1
    jmp .L_loop_j_tmp
    
.L_loop_j_tmp_done:
    # Store tmp[i]
    movsd [r9 + r10*8], xmm1
    
    # Update y[j] += A[i][j] * tmp[i] for all j
    xor r11, r11
    
.L_loop_j_y:
    cmp r11, rsi
    jge .L_loop_j_y_done
    
    # Calculate index i*n + j
    mov rax, r10
    imul rax, rsi
    add rax, r11
    
    # Load A[i][j], multiply by tmp[i]
    movsd xmm2, [rdx + rax*8]
    mulsd xmm2, xmm1
    
    # Load y[j], add, and store back
    movsd xmm3, [r8 + r11*8]
    addsd xmm3, xmm2
    movsd [r8 + r11*8], xmm3
    
    add r11, 1
    jmp .L_loop_j_y
    
.L_loop_j_y_done:
    add r10, 1
    jmp .L_loop_i
    
.L_loop_i_done:
    ret
