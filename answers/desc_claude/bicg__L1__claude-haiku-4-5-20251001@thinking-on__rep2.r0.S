.globl bicg
.type bicg, @function
bicg:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    
    mov r10, [rbp + 16]
    
    test rdi, rdi
    jz .init_done
    
    xorpd xmm0, xmm0
    xor rax, rax
    
.init_loop:
    movsd [rcx + rax*8], xmm0
    inc rax
    cmp rax, rdi
    jl .init_loop
    
.init_done:
    xor r13, r13
    
.row_loop:
    cmp r13, rsi
    jge .row_done
    
    xorpd xmm0, xmm0
    xor r12, r12
    
.q_loop:
    cmp r12, rdi
    jge .q_done
    
    mov rax, r13
    imul rax, rdi
    add rax, r12
    
    movsd xmm1, [rdx + rax*8]
    mulsd xmm1, [r9 + r12*8]
    addsd xmm0, xmm1
    
    inc r12
    jmp .q_loop
    
.q_done:
    movsd [r8 + r13*8], xmm0
    
    movsd xmm3, [r10 + r13*8]
    xor r12, r12
    
.s_loop:
    cmp r12, rdi
    jge .s_done
    
    mov rax, r13
    imul rax, rdi
    add rax, r12
    
    movsd xmm1, [rdx + rax*8]
    movsd xmm2, [rcx + r12*8]
    mulsd xmm1, xmm3
    addsd xmm2, xmm1
    movsd [rcx + r12*8], xmm2
    
    inc r12
    jmp .s_loop
    
.s_done:
    inc r13
    jmp .row_loop
    
.row_done:
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
