.globl lower_bound
lower_bound:
    push rbx
    push r12
    
    xor r9, r9
    
.loop_keys:
    cmp r9, rdx
    jge .done
    
    mov r12, [rcx + r9*8]
    
    xor r10, r10
    mov r11, rdi
    
.binary_search:
    cmp r10, r11
    jge .binary_done
    
    mov rax, r10
    add rax, r11
    shr rax, 1
    
    mov rbx, [rsi + rax*8]
    cmp rbx, r12
    
    jge .search_left
    
    lea r10, [rax + 1]
    jmp .binary_search
    
.search_left:
    mov r11, rax
    jmp .binary_search
    
.binary_done:
    mov [r8 + r9*8], r10
    inc r9
    jmp .loop_keys
    
.done:
    pop r12
    pop rbx
    ret
