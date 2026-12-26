.globl lower_bound
lower_bound:
    pushq %rbx
    pushq %r12
    
    xorq %r9, %r9
    
.loop_keys:
    cmpq %rdx, %r9
    jge .done
    
    movq (%rcx, %r9, 8), %r12
    
    xorq %r10, %r10
    movq %rdi, %r11
    
.binary_search:
    cmpq %r10, %r11
    jle .binary_done
    
    movq %r10, %rax
    addq %r11, %rax
    shrq $1, %rax
    
    movq (%rsi, %rax, 8), %rbx
    cmpq %r12, %rbx
    
    jge .search_left
    
    leaq 1(%rax), %r10
    jmp .binary_search
    
.search_left:
    movq %rax, %r11
    jmp .binary_search
    
.binary_done:
    movq %r10, (%r8, %r9, 8)
    incq %r9
    jmp .loop_keys
    
.done:
    popq %r12
    popq %rbx
    ret
