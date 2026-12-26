.globl gemm

gemm:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    
    xor r12, r12
.Li:
    cmp r12, rdi
    jge .Ldone
    
    xor r13, r13
.Lj:
    cmp r13, rsi
    jge .Lnext_i
    
    mov rax, r12
    imul rsi, rax
    add rax, r13
    
    movsd (%rcx, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    
    xor r14, r14
.Lk:
    cmp r14, rdx
    jge .Lend_inner
    
    mov r10, r12
    imul rdx, r10
    add r10, r14
    movsd (%r8, %r10, 8), %xmm3
    
    mov r11, r14
    imul rsi, r11
    add r11, r13
    movsd (%r9, %r11, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2
    
    inc r14
    jmp .Lk
    
.Lend_inner:
    mov rax, r12
    imul rsi, rax
    add rax, r13
    
    movsd %xmm2, (%rcx, %rax, 8)
    
    inc r13
    jmp .Lj
    
.Lnext_i:
    inc r12
    jmp .Li
    
.Ldone:
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
