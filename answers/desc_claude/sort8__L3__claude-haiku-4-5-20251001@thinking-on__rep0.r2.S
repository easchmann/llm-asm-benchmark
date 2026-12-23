.globl sort8

sort8:
    testq %rdi, %rdi
    jle .done
    
    xorq %r8, %r8
    
.next_group:
    cmpq %rdi, %r8
    jge .done
    
    leaq (%rsi, %r8, 8), %r9
    
    xorq %r10, %r10
    
.next_pass:
    cmpq $7, %r10
    jge .group_done
    
    xorq %r11, %r11
    movq $7, %rcx
    subq %r10, %rcx
    
.next_compare:
    cmpq %rcx, %r11
    jge .next_pass_inc
    
    movq (%r9, %r11, 8), %rax
    movq 8(%r9, %r11, 8), %rdx
    cmpq %rdx, %rax
    jle .no_swap
    
    movq %rdx, (%r9, %r11, 8)
    movq %rax, 8(%r9, %r11, 8)
    
.no_swap:
    incq %r11
    jmp .next_compare
    
.next_pass_inc:
    incq %r10
    jmp .next_pass
    
.group_done:
    addq $8, %r8
    jmp .next_group
    
.done:
    ret
