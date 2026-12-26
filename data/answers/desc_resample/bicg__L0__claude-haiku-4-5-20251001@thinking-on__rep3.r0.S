.globl bicg
bicg:
    push rbp
    mov rbp, rsp
    push r12
    
    # rdi = m
    # rsi = n
    # rdx = A (pointer)
    # rcx = s (pointer)
    # r8  = q (pointer)
    # r9  = p (pointer)
    # [rbp+16] = r (pointer, 7th argument on stack)
    
    # Initialize s[0..m-1] = 0.0
    xorpd xmm0, xmm0
    xor rax, rax
    cmp rdi, 0
    jle .L_init_done
    
.L_init_loop:
    cmp rax, rdi
    jge .L_init_done
    movsd [rcx + rax*8], xmm0
    inc rax
    jmp .L_init_loop
    
.L_init_done:
    # Load pointer to r array
    mov r11, [rbp+16]
    
    # Main loop: for i = 0 to n-1
    xor r10, r10
    cmp rsi, 0
    jle .L_main_done
    
.L_main_loop:
    cmp r10, rsi
    jge .L_main_done
    
    # Initialize q[i] = 0.0
    xorpd xmm0, xmm0
    movsd [r8 + r10*8], xmm0
    
    # Load r[i]
    movsd xmm1, [r11 + r10*8]
    
    # Inner loop: for j = 0 to m-1
    xor rax, rax
    cmp rdi, 0
    jle .L_inner_done
    
.L_inner_loop:
    cmp rax, rdi
    jge .L_inner_done
    
    # Compute index for A[i*m + j]
    mov r12, r10
    imul r12, rdi
    add r12, rax
    
    # Load A[i*m + j]
    movsd xmm2, [rdx + r12*8]
    
    # s[j] += r[i] * A[i*m + j]
    movsd xmm3, [rcx + rax*8]
    movsd xmm4, xmm1
    mulsd xmm4, xmm2
    addsd xmm3, xmm4
    movsd [rcx + rax*8], xmm3
    
    # q[i] += A[i*m + j] * p[j]
    movsd xmm3, [r8 + r10*8]
    movsd xmm4, xmm2
    movsd xmm5, [r9 + rax*8]
    mulsd xmm4, xmm5
    addsd xmm3, xmm4
    movsd [r8 + r10*8], xmm3
    
    inc rax
    jmp .L_inner_loop
    
.L_inner_done:
    inc r10
    jmp .L_main_loop
    
.L_main_done:
    pop r12
    pop rbp
    ret
