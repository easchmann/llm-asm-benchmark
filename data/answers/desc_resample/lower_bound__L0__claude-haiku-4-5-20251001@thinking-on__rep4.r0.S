.globl lower_bound
lower_bound:
    push rbx
    
    xor r9, r9
    
.outer_loop:
    cmp r9, rdx
    jge .done
    
    mov r10, [rcx + r9*8]
    
    xor r11, r11
    mov rax, rdi
    
.binary_search:
    cmp r11, rax
    jge .binary_done
    
    mov rbx, rax
    sub rbx, r11
    shr rbx, 1
    add rbx, r11
    
    mov rcx, [rsi + rbx*8]
    cmp rcx, r10
    jl .search_right
    
    mov rax, rbx
    jmp .binary_search
    
.search_right:
    lea r11, [rbx + 1]
    jmp .binary_search
    
.binary_done:
    mov [r8 + r9*8], r11
    
    inc r9
    jmp .outer_loop
    
.done:
    pop rbx
    ret
