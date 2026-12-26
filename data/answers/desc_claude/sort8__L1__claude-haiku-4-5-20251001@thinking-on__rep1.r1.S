.section .text
.globl sort8

sort8:
    pushq %rbx
    testq %rdi, %rdi
    jz .done
    
    xorq %rax, %rax
    
.loop_groups:
    cmpq %rdi, %rax
    jge .done
    
    movq %rax, %rcx
    shlq $3, %rcx
    addq %rsi, %rcx
    
    movq $7, %rdx
    
.bubble_pass:
    testq %rdx, %rdx
    jz .bubble_done
    
    xorq %r8, %r8
    xorq %rbx, %rbx
    
.bubble_inner:
    cmpq $7, %rbx
    jge .bubble_pass_end
    
    movq %rbx, %r9
    shlq $3, %r9
    movq (%rcx, %r9), %r10
    movq 8(%rcx, %r9), %r11
    
    cmpq %r11, %r10
    jle .no_swap
    
    movq %r11, (%rcx, %r9)
    movq %r10, 8(%rcx, %r9)
    incq %r8
    
.no_swap:
    incq %rbx
    jmp .bubble_inner
    
.bubble_pass_end:
    testq %r8, %r8
    jz .bubble_done
    
    decq %rdx
    jmp .bubble_pass
    
.bubble_done:
    addq $8, %rax
    jmp .loop_groups
    
.done:
    popq %rbx
    ret
