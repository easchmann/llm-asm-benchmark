.globl lower_bound
lower_bound:
    xorq %r9, %r9
    
.L_outer_loop:
    cmpq %rdx, %r9
    jge .L_done
    
    movq (%rcx, %r9, 8), %r10
    
    xorq %r11, %r11
    movq %rdi, %r12
    
.L_binary_search:
    cmpq %r12, %r11
    jge .L_next_query
    
    movq %r12, %r13
    subq %r11, %r13
    shrq $1, %r13
    addq %r11, %r13
    
    movq (%rsi, %r13, 8), %r14
    
    cmpq %r10, %r14
    jl .L_move_lo
    
    movq %r13, %r12
    jmp .L_binary_search
    
.L_move_lo:
    leaq 1(%r13), %r11
    jmp .L_binary_search
    
.L_next_query:
    movq %r11, (%r8, %r9, 8)
    incq %r9
    jmp .L_outer_loop
    
.L_done:
    ret
