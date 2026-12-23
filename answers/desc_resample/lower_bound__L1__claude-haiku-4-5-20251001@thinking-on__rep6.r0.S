.globl lower_bound

lower_bound:
    pushq %r12
    pushq %r13
    
    xorq %r9, %r9
    
loop_queries:
    cmpq %rdx, %r9
    jge done
    
    xorq %r10, %r10
    movq %rdi, %r11
    
    movq (%rcx, %r9, 8), %r12
    
binary_search:
    cmpq %r11, %r10
    jge search_done
    
    movq %r10, %rax
    addq %r11, %rax
    shrq $1, %rax
    
    movq (%rsi, %rax, 8), %r13
    
    cmpq %r12, %r13
    jl left_half
    
    movq %rax, %r11
    jmp binary_search
    
left_half:
    leaq 1(%rax), %r10
    jmp binary_search
    
search_done:
    movq %r10, (%r8, %r9, 8)
    
    addq $1, %r9
    jmp loop_queries
    
done:
    popq %r13
    popq %r12
    ret
