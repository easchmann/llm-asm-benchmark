.globl spmv
spmv:
    push r12
    push r13
    
    mov r10, [rsp+24]
    
    xor r11, r11
    
loop_rows:
    cmp r11, rdi
    jge done
    
    mov rax, [rdx + r11*8]
    mov r12, [rdx + r11*8 + 8]
    
    xorpd xmm0, xmm0
    
    cmp rax, r12
    jge store_result
    
loop_elements:
    mov r13, [rcx + rax*8]
    
    movsd xmm1, [r8 + rax*8]
    movsd xmm2, [r9 + r13*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rax
    cmp rax, r12
    jl loop_elements
    
store_result:
    movsd [r10 + r11*8], xmm0
    
    inc r11
    jmp loop_rows
    
done:
    pop r13
    pop r12
    ret
