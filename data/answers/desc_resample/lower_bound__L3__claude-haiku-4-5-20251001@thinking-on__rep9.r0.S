.globl lower_bound
lower_bound:
    pushq   %r12
    pushq   %r13
    
    xorq    %rax, %rax
    
.key_loop:
    cmpq    %rdx, %rax
    jge     .done
    
    movq    (%rcx, %rax, 8), %r12
    
    xorq    %r10, %r10
    movq    %rdi, %r11
    
.binary_search:
    cmpq    %r11, %r10
    jge     .binary_search_done
    
    leaq    (%r10, %r11, 1), %r9
    shrq    $1, %r9
    
    movq    (%rsi, %r9, 8), %r13
    
    cmpq    %r12, %r13
    jge     .else_branch
    
    leaq    1(%r9), %r10
    jmp     .binary_search
    
.else_branch:
    movq    %r9, %r11
    jmp     .binary_search
    
.binary_search_done:
    movq    %r10, (%r8, %rax, 8)
    
    incq    %rax
    jmp     .key_loop
    
.done:
    popq    %r13
    popq    %r12
    ret
