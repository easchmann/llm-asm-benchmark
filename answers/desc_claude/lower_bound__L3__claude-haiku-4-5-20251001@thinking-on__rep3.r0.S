.section .text
.globl lower_bound

lower_bound:
    push %rbx
    
    test %rdx, %rdx
    jz .done
    
    xor %r9d, %r9d
    
.key_loop:
    cmp %r9, %rdx
    jge .done
    
    mov (%rcx, %r9, 8), %r10
    
    xor %r11d, %r11d
    mov %rdi, %rbx
    
.binary_search:
    cmp %r11, %rbx
    jge .store_result
    
    mov %rbx, %rax
    sub %r11, %rax
    shr $1, %rax
    add %r11, %rax
    
    cmp %r10, (%rsi, %rax, 8)
    jl .move_right
    
    mov %rax, %rbx
    jmp .binary_search
    
.move_right:
    lea 1(%rax), %r11
    jmp .binary_search
    
.store_result:
    mov %r11, (%r8, %r9, 8)
    inc %r9
    jmp .key_loop
    
.done:
    pop %rbx
    ret
