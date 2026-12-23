.globl lower_bound
lower_bound:
    # rdi = n
    # rsi = sorted pointer
    # rdx = q
    # rcx = keys pointer
    # r8 = idx pointer
    
    pushq %r12
    pushq %r13
    pushq %r14
    
    xorq %r9, %r9
    
.loop_queries:
    cmpq %rdx, %r9
    jge .done
    
    movq (%rcx, %r9, 8), %r10
    
    xorq %r11, %r11
    movq %rdi, %r12
    
.binary_search:
    cmpq %r12, %r11
    jge .store_result
    
    movq %r11, %r13
    addq %r12, %r13
    shrq $1, %r13
    
    movq (%rsi, %r13, 8), %r14
    cmpq %r10, %r14
    jl .search_right
    
    movq %r13, %r12
    jmp .binary_search
    
.search_right:
    lea 1(%r13), %r11
    jmp .binary_search
    
.store_result:
    movq %r11, (%r8, %r9, 8)
    incq %r9
    jmp .loop_queries
    
.done:
    popq %r14
    popq %r13
    popq %r12
    ret
