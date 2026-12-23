.globl sort8
sort8:
    movq %rdi, %r8
    shrq $3, %r8
    
    testq %r8, %r8
    jz .L_done
    
    xorq %r9, %r9
    
.L_group_loop:
    cmpq %r9, %r8
    jle .L_done
    
    movq %r9, %r10
    shlq $6, %r10
    addq %rsi, %r10
    
    xorq %rcx, %rcx
    
.L_outer:
    cmpq $8, %rcx
    jge .L_next_group
    
    movq (%r10, %rcx, 8), %rax
    movq %rcx, %rdx
    movq %rcx, %r11
    incq %r11
    
.L_find_min:
    cmpq $8, %r11
    jge .L_swap
    
    cmpq %rax, (%r10, %r11, 8)
    jge .L_min_skip
    
    movq (%r10, %r11, 8), %rax
    movq %r11, %rdx
    
.L_min_skip:
    incq %r11
    jmp .L_find_min
    
.L_swap:
    cmpq %rdx, %rcx
    je .L_no_swap
    
    movq (%r10, %rcx, 8), %rax
    movq (%r10, %rdx, 8), %r11
    movq %r11, (%r10, %rcx, 8)
    movq %rax, (%r10, %rdx, 8)
    
.L_no_swap:
    incq %rcx
    jmp .L_outer
    
.L_next_group:
    incq %r9
    jmp .L_group_loop
    
.L_done:
    ret
