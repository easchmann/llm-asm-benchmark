.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A (const double *, row-major matrix)
    # rdx = B (const double *, row-major matrix)
    # rcx = tmp (double *)
    # r8 = x (const double *)
    # r9 = y (double *, output)
    
    xor r10, r10            # i = 0
    
.L_loop_i:
    cmp r10, rdi            # if i >= n, done
    jge .L_end_i
    
    # Compute tmp[i] = sum over j of A[i][j] * x[j]
    xorpd xmm2, xmm2       # sum_tmp = 0.0
    xor r11, r11            # j = 0
    
.L_loop_j_tmp:
    cmp r11, rdi            # if j >= n, done with inner loop
    jge .L_end_j_tmp
    
    # Compute linear index for A: i*n + j
    mov rax, r10
    imul rax, rdi           # rax = i * n
    add rax, r11            # rax = i * n + j
    
    # Accumulate: sum_tmp += A[i][j] * x[j]
    movsd xmm3, [rsi + rax*8]   # xmm3 = A[i][j]
    mulsd xmm3, [r8 + r11*8]    # xmm3 *= x[j]
    addsd xmm2, xmm3            # sum_tmp += xmm3
    
    inc r11
    jmp .L_loop_j_tmp
    
.L_end_j_tmp:
    # Store tmp[i]
    movsd [rcx + r10*8], xmm2
    
    # Compute intermediate y[i] = sum over j of B[i][j] * x[j]
    xorpd xmm2, xmm2       # sum_y = 0.0
    xor r11, r11            # j = 0
    
.L_loop_j_y:
    cmp r11, rdi            # if j >= n, done with inner loop
    jge .L_end_j_y
    
    # Compute linear index for B: i*n + j
    mov rax, r10
    imul rax, rdi           # rax = i * n
    add rax, r11            # rax = i * n + j
    
    # Accumulate: sum_y += B[i][j] * x[j]
    movsd xmm3, [rdx + rax*8]   # xmm3 = B[i][j]
    mulsd xmm3, [r8 + r11*8]    # xmm3 *= x[j]
    addsd xmm2, xmm3            # sum_y += xmm3
    
    inc r11
    jmp .L_loop_j_y
    
.L_end_j_y:
    # Compute final y[i] = alpha * tmp[i] + beta * sum_y
    movsd xmm3, [rcx + r10*8]   # xmm3 = tmp[i]
    mulsd xmm3, xmm0            # xmm3 *= alpha
    mulsd xmm2, xmm1            # xmm2 (sum_y) *= beta
    addsd xmm3, xmm2            # xmm3 = alpha*tmp[i] + beta*sum_y
    movsd [r9 + r10*8], xmm3    # y[i] = result
    
    inc r10
    jmp .L_loop_i
    
.L_end_i:
    ret
