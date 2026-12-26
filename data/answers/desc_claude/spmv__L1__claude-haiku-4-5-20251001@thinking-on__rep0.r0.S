.globl spmv
.text
spmv:
    mov r10, [rsp + 8]
    push rbx
    push r12
    
    xor r11, r11
    
.loop_rows:
    cmp r11, rdi
    jge .done
    
    mov rax, [rdx + r11*8]
    mov rbx, [rdx + r11*8 + 8]
    
    pxor xmm0, xmm0
    
.loop_nz:
    cmp rax, rbx
    jge .end_row
    
    mov r12, [rcx + rax*8]
    movsd xmm1, [r8 + rax*8]
    movsd xmm2, [r9 + r12*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rax
    jmp .loop_nz
    
.end_row:
    movsd [r10 + r11*8], xmm0
    
    inc r11
    jmp .loop_rows
    
.done:
    pop r12
    pop rbx
    ret
