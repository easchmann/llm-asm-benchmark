.text
.globl lower_bound

lower_bound:
    pushq %r12
    pushq %r13
    
    testq %rdx, %rdx
    jz .Ldone
    
    xorq %r9, %r9
    
.Lquery_loop:
    xorq %r10, %r10
    movq %rdi, %r11
    movq (%rcx, %r9, 8), %r12
    
.Lbinary_search:
    cmpq %r11, %r10
    jge .Lbinary_search_done
    
    movq %r10, %rax
    addq %r11, %rax
    shrq $1, %rax
    
    movq (%rsi, %rax, 8), %r13
    
    cmpq %r12, %r13
    jl .Lgo_right
    
    movq %rax, %r11
    jmp .Lbinary_search
    
.Lgo_right:
    leaq 1(%rax), %r10
    jmp .Lbinary_search
    
.Lbinary_search_done:
    movq %r10, (%r8, %r9, 8)
    
    incq %r9
    cmpq %rdx, %r9
    jl .Lquery_loop
    
.Ldone:
    popq %r13
    popq %r12
    ret
