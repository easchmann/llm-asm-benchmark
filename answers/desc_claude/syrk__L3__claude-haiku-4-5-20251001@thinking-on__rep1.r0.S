.globl syrk
syrk:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push r15
    
    xor r12, r12
    
.loop_i:
    cmp r12, rdi
    jge .done
    
    xor r13, r13
    
.loop_j:
    cmp r13, r12
    jg .next_i
    
    mov rax, r12
    imul rax, rdi
    add rax, r13
    
    movsd xmm2, [r8 + rax*8]
    
    movsd xmm3, xmm1
    mulsd xmm3, xmm2
    
    mov rax, r12
    imul rax, rsi
    lea r14, [r9 + rax*8]
    
    mov rax, r13
    imul rax, rsi
    lea r15, [r9 + rax*8]
    
    xorpd xmm4, xmm4
    xor rax, rax
    
.dot_loop:
    cmp rax, rsi
    jge .dot_done
    
    movsd xmm5, [r14 + rax*8]
    movsd xmm6, [r15 + rax*8]
    mulsd xmm5, xmm6
    addsd xmm4, xmm5
    
    inc rax
    jmp .dot_loop
    
.dot_done:
    movsd xmm5, xmm0
    mulsd xmm5, xmm4
    
    addsd xmm3, xmm5
    
    mov rax, r12
    imul rax, rdi
    add rax, r13
    movsd [r8 + rax*8], xmm3
    
    inc r13
    jmp .loop_j
    
.next_i:
    inc r12
    jmp .loop_i
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
