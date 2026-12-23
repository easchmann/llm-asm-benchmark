.text
.globl lower_bound
lower_bound:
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
    
    mov %rax, %rcx
    sub %r11, %rcx
    shr $1, %rcx
    add %r11, %rcx
    
    movq (%rsi, %rcx, 8), %rdx
    cmp %r10, %rdx
    jl .mid_less
    
    mov %rcx, %rax
    jmp .binary_search
    
.mid_less:
    lea 1(%rcx), %r11
    jmp .binary_search
    
.store_result:
    movq %r11, (%r8, %r9, 8)
    inc %r9
    jmp .loop_queries
    
.done:
    ret
