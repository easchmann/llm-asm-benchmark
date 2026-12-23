.globl lower_bound
lower_bound:
    pushq %r12
    
    xorq %r9, %r9
    
.loop_keys:
    cmpq %rdx, %r9
    jge .done
    
    movq (%rcx, %r9, 8), %r10
    
    xorq %r11, %r11
    movq %rdi, %rax
    
.binary_search:
    cmpq %rax, %r11
    jge .bs_done
    
    movq %r11, %r12
    addq %rax, %r12
    shrq $1, %r12
    
    cmpq %r10, (%rsi, %r12, 8)
    jge .bs_right
    
    leaq 1(%r12), %r11
    jmp .binary_search
    
.bs_right:
    movq %r12, %rax
    jmp .binary_search
    
.bs_done:
    movq %r11, (%r8, %r9, 8)
    incq %r9
    jmp .loop_keys
    
.done:
    popq %r12
    ret
