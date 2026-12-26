.globl spmv
.text
spmv:
    mov rax, [rsp + 8]
    xor r10, r10
    
.outer_loop:
    cmp r10, rdi
    jge .done
    
    xorpd xmm0, xmm0
    
    mov r11, [rdx + r10*8]
    mov r12, [rdx + r10*8 + 8]
    
    mov r13, r11
    
.inner_loop:
    cmp r13, r12
    jge .inner_done
    
    mov r14, [rcx + r13*8]
    movsd xmm1, [r8 + r13*8]
    movsd xmm2, [r9 + r14*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r13
    jmp .inner_loop
    
.inner_done:
    movsd [rax + r10*8], xmm0
    inc r10
    jmp .outer_loop
    
.done:
    ret
