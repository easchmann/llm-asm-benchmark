.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %r12
    pushq %r13
    
    # rdi = n
    # rsi = sorted (pointer)
    # rdx = q
    # rcx = keys (pointer)
    # r8 = idx (pointer)
    
    testq %rdx, %rdx
    jz .return
    
    xorq %r9, %r9
    
.key_loop:
    cmpq %rdx, %r9
    jge .return
    
    movq (%rcx, %r9, 8), %r10
    
    xorq %r11, %r11
    movq %rdi, %r12
    
.binary_search:
    cmpq %r12, %r11
    jge .search_done
    
    movq %r11, %rax
    addq %r12, %rax
    shrq $1, %rax
    
    movq (%rsi, %rax, 8), %r13
    
    cmpq %r10, %r13
    jl .left_half
    
    movq %rax, %r12
    jmp .binary_search
    
.left_half:
    leaq 1(%rax), %r11
    jmp .binary_search
    
.search_done:
    movq %r11, (%r8, %r9, 8)
    
    incq %r9
    jmp .key_loop
    
.return:
    popq %r13
    popq %r12
    ret
