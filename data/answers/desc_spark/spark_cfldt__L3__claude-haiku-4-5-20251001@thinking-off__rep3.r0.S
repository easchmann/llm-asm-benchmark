.globl spark_cfldt
.text
spark_cfldt:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of cells)
    # rsi = q (pointer to array of doubles)
    # xmm0 = dx
    # xmm1 = cfl
    
    push rbx
    sub rsp, 8
    
    # Initialize max_rate to 0.0
    xorpd xmm2, xmm2
    
    test rdi, rdi
    jle .return_dbl_max_exit
    
    xor rcx, rcx
    
    # Save dx and cfl
    movsd xmm10, xmm0
    movsd xmm11, xmm1
    
    # Precompute 1/dx
    mov eax, 1
    cvtsi2sd xmm12, eax
    divsd xmm12, xmm10
    
    # Create abs mask on stack
    mov rax, 0x7fffffffffffffff
    mov [rsp], rax
    
.loop_cells:
    cmp rcx, rdi
    jge .loop_done
    
    # Calculate offset: 7*i*8
    mov rax, rcx
    imul rax, 56
    
    # Load cell data
    movsd xmm3, [rsi + rax]
    movsd xmm4, [rsi + rax + 8]
    movsd xmm5, [rsi + rax + 32]
    movsd xmm6, [rsi + rax + 40]
    
    # Calculate |vx|
    movsd xmm7, xmm4
    andpd xmm7, [rsp]
    
    # Calculate soundspeed
    movsd xmm8, xmm6
    mulsd xmm8, xmm5
    divsd xmm8, xmm3
    sqrtsd xmm8, xmm8
    
    # rate = |vx| + soundspeed
    addsd xmm7, xmm8
    
    # rate = rate / dx
    mulsd xmm7, xmm12
    
    # Update max_rate
    comisd xmm7, xmm2
    jbe .skip_update
    movsd xmm2, xmm7
    
.skip_update:
    inc rcx
    jmp .loop_cells
    
.loop_done:
    # Check if max_rate is zero
    xorpd xmm3, xmm3
    comisd xmm2, xmm3
    je .return_dbl_max_exit
    
    # Result = cfl / max_rate
    movsd xmm0, xmm11
    divsd xmm0, xmm2
    add rsp, 8
    pop rbx
    ret
    
.return_dbl_max_exit:
    mov rax, 0x7fefffffffffffff
    movq xmm0, rax
    add rsp, 8
    pop rbx
    ret
