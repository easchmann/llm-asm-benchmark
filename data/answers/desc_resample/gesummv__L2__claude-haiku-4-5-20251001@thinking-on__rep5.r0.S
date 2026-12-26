.globl gesummv
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    test rdi, rdi
    jle .done_empty
    
    xor r10, r10          # i = 0
    
.loop_i:
    cmp r10, rdi
    jge .done
    
    xorpd xmm2, xmm2     # accumulator for A*x[i]
    xorpd xmm3, xmm3     # accumulator for B*x[i]
    
    xor r11, r11          # j = 0
    
.loop_j:
    cmp r11, rdi
    jge .finish_row
    
    # Calculate byte offset for A[i,j] and B[i,j]: (i*n + j)*8
    mov rax, r10
    imul rax, rdi
    add rax, r11
    shl rax, 3
    
    # Calculate byte offset for x[j]: j*8
    mov r12, r11
    shl r12, 3
    
    # Load values
    movsd xmm4, [rsi + rax]  # A[i,j]
    movsd xmm5, [rdx + rax]  # B[i,j]
    movsd xmm6, [r8 + r12]   # x[j]
    
    # Accumulate A[i,j] * x[j]
    mulsd xmm4, xmm6
    addsd xmm2, xmm4
    
    # Accumulate B[i,j] * x[j]
    mulsd xmm5, xmm6
    addsd xmm3, xmm5
    
    inc r11
    jmp .loop_j
    
.finish_row:
    # Calculate byte offset for row i
    mov rax, r10
    shl rax, 3
    
    # Store tmp[i]
    movsd [rcx + rax], xmm2
    
    # Compute y[i] = alpha * tmp[i] + beta * (B*x)[i]
    movsd xmm4, xmm2      # tmp[i]
    mulsd xmm4, xmm0      # alpha * tmp[i]
    mulsd xmm3, xmm1      # beta * (B*x)[i]
    addsd xmm4, xmm3
    
    # Store y[i]
    movsd [r9 + rax], xmm4
    
    inc r10
    jmp .loop_i
    
.done:
    ret
    
.done_empty:
    ret
