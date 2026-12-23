.globl spark_flattening
spark_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    
    movsd const_1(%rip), %xmm8
    movsd const_085(%rip), %xmm9
    movsd const_075(%rip), %xmm10
    movsd const_1e_99(%rip), %xmm11
    movsd const_01(%rip), %xmm12
    movsd const_05(%rip), %xmm13
    
    xor %eax, %eax
    
loop_i:
    cmp %edi, %eax
    jge done_loop_i
    
    movsd %xmm8, %xmm14
    
    mov $-1, %ecx
    
loop_j:
    cmp $2, %ecx
    jge done_loop_j
    
    mov %eax, %ebx
    add %ecx, %ebx
    
    mov %ebx, %r8d
    imul $7, %r8d
    add $14, %r8d
    
    mov %ebx, %r9d
    imul $7, %r9d
    add $21, %r9d
    
    mov %ebx, %r10d
    imul $7, %r10d
    add $28, %r10d
    
    mov %ebx, %r11d
    imul $7, %r11d
    add $35, %r11d
    
    mov %ebx, %r12d
    imul $7, %r12d
    add $7, %r12d
    
    movsd 32(%rsi, %r8, 8), %xmm0
    movsd 32(%rsi, %r9, 8), %xmm1
    movsd 32(%rsi, %r10, 8), %xmm2
    movsd 32(%rsi, %r11, 8), %xmm3
    movsd 32(%rsi, %r12, 8), %xmm4
    
    movsd %xmm2, %xmm5
    subsd %xmm0, %xmm5
    andpd abs_mask(%rip), %xmm5
    
    movsd %xmm3, %xmm6
    subsd %xmm4, %xmm6
    andpd abs_mask(%rip), %xmm6
    
    maxsd %xmm11, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    
    movsd 40(%rsi, %r9, 8), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm5, %xmm2
    divsd %xmm0, %xmm2
    
    movsd %xmm9, %xmm3
    subsd %xmm7, %xmm3
    divsd %xmm12, %xmm3
    minsd %xmm8, %xmm3
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm3
    
    movsd 8(%rsi, %r10, 8), %xmm0
    movsd 8(%rsi, %r8, 8), %xmm1
    
    ucomisd %xmm1, %xmm0
    jnb else_branch
    
    movsd %xmm10, %xmm4
    subsd %xmm2, %xmm4
    divsd %xmm13, %xmm4
    minsd %xmm8, %xmm4
    maxsd %xmm4, %xmm3
    
    jmp end_if_branch
    
else_branch:
    movsd %xmm8, %xmm3
    
end_if_branch:
    minsd %xmm3, %xmm14
    
    inc %ecx
    jmp loop_j
    
done_loop_j:
    mov %rax, %r8
    imul $8, %r8
    movsd %xmm14, (%rdx, %r8, 1)
    
    inc %eax
    jmp loop_i
    
done_loop_i:
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
const_1: .double 1.0
const_085: .double 0.85
const_075: .double 0.75
const_1e_99: .double 1e-99
const_01: .double 0.1
const_05: .double 0.5
.align 16
abs_mask: .quad 0x7FFFFFFFFFFFFFFF
.quad 0x7FFFFFFFFFFFFFFF
