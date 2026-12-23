.globl bicg
bicg:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    sub rsp, 8          # Align stack to 16 bytes
    
    mov r10, [rbp + 16] # r pointer (7th argument from stack)
    
    # Initialize s to 0.0
    # for (long i = 0; i < m; i++) s[i] = 0.0;
    test rdi, rdi
    jz skip_init
    
    vxorpd ymm0, ymm0, ymm0
    xor rax, rax
    
init_loop:
    cmp rax, rdi
    jge skip_init
    
    # Try to process 4 doubles at a time
    lea rbx, [rax + 4]
    cmp rbx, rdi
    jg init_scalar
    
    vmovupd [rcx + rax * 8], ymm0
    add rax, 4
    jmp init_loop
    
init_scalar:
    movsd [rcx + rax * 8], xmm0
    inc rax
    jmp init_loop
    
skip_init:
    # Main loop over rows
    xor r11, r11        # i = 0
    
row_loop:
    cmp r11, rsi
    jge end_row_loop
    
    # Load r[i]
    movsd xmm14, [r10 + r11 * 8]
    
    # Initialize q[i] accumulator
    vxorpd ymm1, ymm1, ymm1
    
    xor r12, r12        # j = 0
    
col_loop:
    cmp r12, rdi
    jge end_col_loop
    
    # Compute A index: i * m + j
    mov r13, r11
    imul r13, rdi
    add r13, r12
    
    # Load A[i*m+j]
    movsd xmm2, [rdx + r13 * 8]
    
    # Load p[j]
    movsd xmm3, [r9 + r12 * 8]
    
    # Load current s[j]
    movsd xmm4, [rcx + r12 * 8]
    
    # s[j] = s[j] + r[i] * A[i*m+j]
    movsd xmm5, xmm2
    mulsd xmm5, xmm14
    addsd xmm4, xmm5
    movsd [rcx + r12 * 8], xmm4
    
    # q[i] = q[i] + A[i*m+j] * p[j]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc r12
    jmp col_loop
    
end_col_loop:
    # Store q[i]
    movsd [r8 + r11 * 8], xmm1
    
    inc r11
    jmp row_loop
    
end_row_loop:
    add rsp, 8
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
