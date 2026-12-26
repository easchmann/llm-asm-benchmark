.globl lower_bound
lower_bound:
    pushq %r12
    pushq %r13
    
    xorq %r9, %r9
    
query_loop:
    cmpq %rdx, %r9
    jge done
    
    movq (%rcx,%r9,8), %r10
    
    xorq %r11, %r11
    movq %rdi, %r12
    
binary_search:
    cmpq %r12, %r11
    jge search_done
    
    movq %r12, %rax
    subq %r11, %rax
    shrq $1, %rax
    addq %r11, %rax
    
    movq (%rsi,%rax,8), %r13
    
    cmpq %r10, %r13
    jge else_branch
    
    leaq 1(%rax), %r11
    jmp binary_search
    
else_branch:
    movq %rax, %r12
    jmp binary_search
    
search_done:
    movq %r11, (%r8,%r9,8)
    incq %r9
    jmp query_loop
    
done:
    popq %r13
    popq %r12
    retq
