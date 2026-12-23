.globl lower_bound
lower_bound:
    pushq %r13
    
    xorq %r9, %r9
    
.loop_keys:
    cmpq %r9, %rdx
    jge .exit
    
    movq (%rcx, %r9, 8), %rax
    
    xorq %r10, %r10
    movq %rdi, %r11
    
.binary_search:
    cmpq %r10, %r11
    jge .found_bound
    
    leaq (%r10, %r11), %r13
    shrq $1, %r13
    
    cmpq %rax, (%rsi, %r13, 8)
    jl .move_low
    
    movq %r13, %r11
    jmp .binary_search
    
.move_low:
    leaq 1(%r13), %r10
    jmp .binary_search
    
.found_bound:
    movq %r10, (%r8, %r9, 8)
    incq %r9
    jmp .loop_keys
    
.exit:
    popq %r13
    ret
