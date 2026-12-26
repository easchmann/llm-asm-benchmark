.section .data
.align 2
NET:
    .byte 0, 1, 2, 3, 4, 5, 6, 7, 0, 2, 1, 3, 4, 6, 5, 7, 1, 2, 5, 6
    .byte 0, 4, 3, 7, 1, 5, 2, 6, 1, 4, 3, 6, 2, 4, 3, 5, 3, 4

.section .text
.globl sort8
sort8:
    xorq %r8, %r8
    
.group_loop:
    cmpq %rdi, %r8
    jge .done
    
    leaq (%rsi, %r8, 8), %r9
    xorq %r10, %r10
    
.comp_loop:
    cmpq $19, %r10
    jge .next_group
    
    leaq NET(%rip), %rax
    movzbl (%rax, %r10, 2), %ecx
    movzbl 1(%rax, %r10, 2), %edx
    
    movq (%r9, %rcx, 8), %rax
    movq (%r9, %rdx, 8), %r11
    
    cmpq %r11, %rax
    jle .no_swap
    
    movq %r11, (%r9, %rcx, 8)
    movq %rax, (%r9, %rdx, 8)
    
.no_swap:
    incq %r10
    jmp .comp_loop
    
.next_group:
    addq $8, %r8
    jmp .group_loop
    
.done:
    ret
