.section .data
.align 8
NET:
    .byte 0, 1, 2, 3, 4, 5, 6, 7
    .byte 0, 2, 1, 3, 4, 6, 5, 7
    .byte 1, 2, 5, 6, 0, 4, 3, 7
    .byte 1, 5, 2, 6, 1, 4, 3, 6
    .byte 2, 4, 3, 5, 3, 4

.section .text
.globl sort8
.align 16

sort8:
    pushq %r12
    pushq %r13
    pushq %r14
    
    xorq %rcx, %rcx
    lea NET(%rip), %r9
    
loop_groups:
    cmpq %rdi, %rcx
    jge done
    
    movq %rsi, %rax
    addq %rcx, %rax
    
    xorq %r8, %r8
    
loop_comparisons:
    cmpq $19, %r8
    jge next_group
    
    movzbl (%r9, %r8, 2), %r10d
    movzbl 1(%r9, %r8, 2), %r11d
    
    movq (%rax, %r10, 8), %r12
    movq (%rax, %r11, 8), %r13
    
    movq %r12, %r14
    cmpq %r13, %r12
    cmovgq %r13, %r12
    cmovgq %r14, %r13
    
    movq %r12, (%rax, %r10, 8)
    movq %r13, (%rax, %r11, 8)
    
    incq %r8
    jmp loop_comparisons
    
next_group:
    addq $8, %rcx
    jmp loop_groups
    
done:
    popq %r14
    popq %r13
    popq %r12
    ret
