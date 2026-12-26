.globl lower_bound
lower_bound:
    pushq %r12
    pushq %r13
    
    xorq %r9, %r9
    
.query_loop:
    cmpq %rdx, %r9
    jge .done
    
    movq (%rcx, %r9, 8), %rax
    
    xorq %r10, %r10
    movq %rdi, %r11
    
.binary_search:
    cmpq %r11, %r10
    jge .search_done
    
    movq %r10, %r12
    addq %r11, %r12
    shrq $1, %r12
    
    movq (%rsi, %r12, 8), %r13
    
    cmpq %rax, %r13
    jge .mid_greater_equal
    
    movq %r12, %r10
    incq %r10
    jmp .binary_search
    
.mid_greater_equal:
    movq %r12, %r11
    jmp .binary_search
    
.search_done:
    movq %r10, (%r8, %r9, 8)
    
    incq %r9
    jmp .query_loop
    
.done:
    popq %r13
    popq %r12
    ret
