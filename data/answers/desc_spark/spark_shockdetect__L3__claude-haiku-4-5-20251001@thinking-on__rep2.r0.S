.globl spark_shockdetect

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    
    test %rdi, %rdi
    jz .done
    
    xor %r8, %r8
    
.loop:
    cmp %rdi, %r8
    jge .done
    
    mov %r8, %rax
    imul $7, %rax
    lea (%rsi, %rax, 8), %r9
    
    movsd 32(%r9), %xmm1
    movsd 88(%r9), %xmm2
    movsd 144(%r9), %xmm3
    
    movsd %xmm3, %xmm4
    subsd %xmm1, %xmm4
    andpd .abs_mask(%rip), %xmm4
    divsd .two(%rip), %xmm4
    
    movsd %xmm1, %xmm5
    minsd %xmm2, %xmm5
    minsd %xmm3, %xmm5
    mulsd .half(%rip), %xmm5
    
    comisd %xmm5, %xmm4
    jb .not_shock
    
    movsd 120(%r9), %xmm4
    subsd 8(%r9), %xmm4
    divsd .two(%rip), %xmm4
    
    movsd 0(%r9), %xmm5
    maxsd %xmm0, %xmm5
    movsd 40(%r9), %xmm6
    mulsd %xmm1, %xmm6
    divsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm6
    
    movsd 56(%r9), %xmm5
    maxsd %xmm0, %xmm5
    movsd 96(%r9), %xmm7
    mulsd %xmm2, %xmm7
    divsd %xmm5, %xmm7
    sqrtsd %xmm7, %xmm7
    
    movsd 112(%r9), %xmm5
    maxsd %xmm0, %xmm5
    movsd 152(%r9), %xmm8
    mulsd %xmm3, %xmm8
    divsd %xmm5, %xmm8
    sqrtsd %xmm8, %xmm8
    
    minsd %xmm7, %xmm6
    minsd %xmm8, %xmm6
    
    mulsd .neg_one_tenth(%rip), %xmm6
    
    comisd %xmm6, %xmm4
    ja .not_shock
    
    mov $1, %rax
    mov %rax, (%rcx, %r8, 8)
    jmp .next_cell
    
.not_shock:
    mov $0, %rax
    mov %rax, (%rcx, %r8, 8)
    
.next_cell:
    inc %r8
    jmp .loop
    
.done:
    leave
    ret

.section .rodata
.align 8
.abs_mask: .quad 0x7fffffffffffffff
.two: .double 2.0
.half: .double 0.5
.neg_one_tenth: .double -0.1
