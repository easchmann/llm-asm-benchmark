.text
.globl lower_bound
lower_bound:
    push %rbx
    push %r12
    
    xor %r9, %r9
    
.loop_queries:
    cmp %rdx, %r9
    jge .done
    
    movq (%rcx, %r9, 8), %r10
    
    xor %r11, %r11
    mov %rdi, %rax
    
.binary_search:
    cmp %rax, %r11
    jge .store_result
    
    mov %rax, %r12
    sub %r11, %r12
    shr $1, %r12
    add %r11, %r12
    
    movq (%rsi, %r12, 8), %rbx
    
    cmp %r10, %rbx
    jl .mid_less
    
    mov %r12, %rax
    jmp .binary_search
    
.mid_less:
    lea 1(%r12), %r11
    jmp .binary_search
    
.store_result:
    movq %r11, (%r8, %r9, 8)
    inc %r9
    jmp .loop_queries
    
.done:
    pop %r12
    pop %rbx
    ret
