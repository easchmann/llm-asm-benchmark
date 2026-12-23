.globl gesummv
gesummv:
    # Arguments (System V x86-64 calling convention):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    test rdi, rdi
    jle .Lend
    
    xor r10, r10        # i = 0
    
.Lloop_i:
    cmp r10, rdi
    jge .Lend
    
    # Compute tmp[i] = alpha * (A[i] . x)
    xorpd xmm2, xmm2    # accumulator for dot product
    xor r11, r11        # j = 0
    
.Lloop_j_a:
    cmp r11, rdi
    jge .Lend_loop_j_a
    
    # Compute linear index: i*n + j
    mov rax, r10
    imul rax, rdi
    add rax, r11
    
    # Load A[i*n + j] and x[j]
    movsd xmm3, [rsi + rax*8]
    movsd xmm4, [r8 + r11*8]
    
    # Multiply and accumulate
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r11
    jmp .Lloop_j_a
    
.Lend_loop_j_a:
    # tmp[i] = alpha * sum
    mulsd xmm2, xmm0
    movsd [rcx + r10*8], xmm2
    
    # Compute y[i] = beta * (B[i] . x) + tmp[i]
    xorpd xmm2, xmm2    # accumulator for dot product
    xor r11, r11        # j = 0
    
.Lloop_j_b:
    cmp r11, rdi
    jge .Lend_loop_j_b
    
    # Compute linear index: i*n + j
    mov rax, r10
    imul rax, rdi
    add rax, r11
    
    # Load B[i*n + j] and x[j]
    movsd xmm3, [rdx + rax*8]
    movsd xmm4, [r8 + r11*8]
    
    # Multiply and accumulate
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r11
    jmp .Lloop_j_b
    
.Lend_loop_j_b:
    # y[i] = beta * sum + tmp[i]
    mulsd xmm2, xmm1
    movsd xmm3, [rcx + r10*8]
    addsd xmm2, xmm3
    movsd [r9 + r10*8], xmm2
    
    inc r10
    jmp .Lloop_i
    
.Lend:
    ret
