.globl spark_weno
.text
.align 16

spark_weno:
    push rbp
    mov rsp, rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 256
    
    # rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres
    # r9 = qm, [rbp+16] = qp
    mov r10, [rbp + 16]
    
    movsd [rsp], xmm0
    movsd [rsp + 8], xmm1
    
    xor r11d, r11d
    
.for_i:
    cmp r11d, edi
    jge .end
    
    movsd xmm15, [rdx + r11*8]
    
    xor r12d, r12d
    
.for_v:
    cmp r12d, 7
    jge .next_i
    
    mov eax, r11d
    sub eax, 2
    add eax, 2
    imul eax, 7
    add eax, r12d
    movsd xmm2, [rsi + rax*8]
    
    mov eax, r11d
    sub eax, 1
    add eax, 2
    imul eax, 7
    add eax, r12d
    movsd xmm3, [rsi + rax*8]
    
    mov eax, r11d
    add eax, 2
    imul eax, 7
    add eax, r12d
    movsd xmm4, [rsi + rax*8]
    
    mov eax, r11d
    add eax, 1
    add eax, 2
    imul eax, 7
    add eax, r12d
    movsd xmm5, [rsi + rax*8]
    
    mov eax, r11d
    add eax, 2
    add eax, 2
    imul eax, 7
    add eax, r12d
    movsd xmm6, [rsi + rax*8]
    
    movsd xmm7, xmm2
    movsd xmm8, xmm3
    movsd xmm9, xmm4
    addsd xmm8, xmm8
    subsd xmm7, xmm8
    addsd xmm7, xmm9
    movsd xmm8, xmm7
    mulsd xmm8, xmm8
    
    movsd xmm7, xmm2
    movsd xmm9, xmm3
    movsd xmm10, xmm4
    addsd xmm9, xmm9
    addsd xmm9, xmm9
    subsd xmm7, xmm9
    addsd xmm10, xmm10
    addsd xmm10, xmm10
    addsd xmm7, xmm10
    movsd xmm9, xmm7
    mulsd xmm9, xmm9
    
    movsd xmm10, [rsp + 32]
    movsd xmm11, [rsp + 40]
    movsd xmm12, [rsp + 48]
    
    mulsd xmm8, xmm10
    mulsd xmm9, xmm11
    addsd xmm8, xmm9
    movsd [rsp + 56], xmm8
    
    movsd xmm7, xmm3
    movsd xmm8, xmm4
    movsd xmm9, xmm5
    addsd xmm8, xmm8
    subsd xmm7, xmm8
    addsd xmm7, xmm9
    movsd xmm8, xmm7
    mulsd xmm8, xmm8
    
    movsd xmm7, xmm3
    subsd xmm7, xmm5
    movsd xmm9, xmm7
    mulsd xmm9, xmm9
    
    mulsd xmm8, xmm10
    mulsd xmm9, xmm11
    addsd xmm8, xmm9
    movsd [rsp + 64], xmm8
    
    movsd xmm7, xmm4
    movsd xmm8, xmm5
    movsd xmm9, xmm6
    addsd xmm8, xmm8
    subsd xmm7, xmm8
    addsd xmm7, xmm9
    movsd xmm8, xmm7
    mulsd xmm8, xmm8
    
    movsd xmm7, xmm4
    addsd xmm7, xmm7
    addsd xmm7, xmm7
    movsd xmm9, xmm5
    addsd xmm9, xmm9
    addsd xmm9, xmm9
    subsd xmm7, xmm9
    addsd xmm7, xmm6
    movsd xmm9, xmm7
    mulsd xmm9, xmm9
    
    mulsd xmm8, xmm10
    mulsd xmm9, xmm11
    addsd xmm8, xmm9
    movsd [rsp + 72], xmm8
    
    inc r12d
    jmp .for_v
    
.next_i:
    inc r11d
    jmp .for_i
    
.end:
    add rsp, 256
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    mov rsp, rbp
    pop rbp
    ret
