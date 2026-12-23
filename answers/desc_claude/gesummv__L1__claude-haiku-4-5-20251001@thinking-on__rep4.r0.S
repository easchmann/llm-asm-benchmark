.globl gesummv
.text
gesummv:
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    test rdi, rdi
    jle .Lreturn
    
    xor r10d, r10d              # i = 0
    
.Lrow_loop:
    cmp r10, rdi
    jge .Lreturn
    
    xorpd xmm2, xmm2            # sum_a = 0 (for tmp[i])
    xorpd xmm3, xmm3            # sum_b = 0 (for intermediate y[i])
    
    xor r11d, r11d              # j = 0
    
.Lcol_loop:
    cmp r11, rdi
    jge .Lcol_loop_end
    
    # Calculate index: i * n + j
    mov rax, r10
    imul rax, rdi
    add rax, r11
    
    # Load A[i*n+j] and x[j]
    movsd xmm4, [rsi + rax*8]   # xmm4 = A[i*n+j]
    movsd xmm6, [r8 + r11*8]    # xmm6 = x[j]
    
    # Compute A[i*n+j] * x[j] and accumulate
    mulsd xmm4, xmm6            # xmm6 = xmm6 * xmm4
    addsd xmm6, xmm2            # xmm2 = xmm2 + xmm6
    
    # Load B[i*n+j] and x[j]
    movsd xmm5, [rdx + rax*8]   # xmm5 = B[i*n+j]
    movsd xmm6, [r8 + r11*8]    # xmm6 = x[j]
    
    # Compute B[i*n+j] * x[j] and accumulate
    mulsd xmm5, xmm6            # xmm6 = xmm6 * xmm5
    addsd xmm6, xmm3            # xmm3 = xmm3 + xmm6
    
    inc r11
    jmp .Lcol_loop
    
.Lcol_loop_end:
    # Store tmp[i] = sum_a
    movsd [rcx + r10*8], xmm2
    
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    movsd xmm4, xmm0            # xmm4 = alpha
    movsd xmm6, xmm2            # xmm6 = tmp[i]
    mulsd xmm4, xmm6            # xmm6 = xmm6 * xmm4
    
    movsd xmm5, xmm1            # xmm5 = beta
    movsd xmm7, xmm3            # xmm7 = y[i]
    mulsd xmm5, xmm7            # xmm7 = xmm7 * xmm5
    
    addsd xmm6, xmm7            # xmm7 = xmm7 + xmm6
    movsd [r9 + r10*8], xmm7
    
    inc r10
    jmp .Lrow_loop
    
.Lreturn:
    ret
