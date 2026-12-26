.globl spark_flattening
.text

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    push %r12
    push %r13
    
    test %rdi, %rdi
    jle .L_end
    
    xor %r12, %r12

.L_i_loop:
    cmp %rdi, %r12
    jge .L_end
    
    movsd const_1_0(%rip), %xmm10
    
    mov %r12, %r13
    sub $1, %r13

.L_ii_loop:
    cmp %r12, %r13
    jg .L_ii_end
    
    mov %r13, %rax
    add $4, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm0
    
    mov %r13, %rax
    add $2, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm1
    
    subsd %xmm1, %xmm0
    
    mov %r13, %rax
    add $5, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm2
    
    mov %r13, %rax
    add $1, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%rsi, %rax, 8), %xmm3
    
    subsd %xmm3, %xmm2
    
    movsd %xmm0, %xmm4
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm4
    jae .L_ad_pos
    negsd %xmm4
.L_ad_pos:
    
    movsd %xmm2, %xmm6
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm6
    jae .L_ad2_pos
    negsd %xmm6
.L_ad2_pos:
    
    movsd const_1e_99(%rip), %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm4, %xmm8
    divsd %xmm6, %xmm8
    
    mov %r13, %rax
    add $3, %rax
    imul $7, %rax
    
    movsd 40(%rsi, %rax, 8), %xmm9
    movsd 32(%rsi, %rax, 8), %xmm11
    mulsd %xmm11, %xmm9
    
    movsd %xmm4, %xmm5
    divsd %xmm9, %xmm5
    
    movsd const_0_85(%rip), %xmm6
    subsd %xmm8, %xmm6
    movsd const_0_1(%rip), %xmm7
    divsd %xmm7, %xmm6
    
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm6
    movsd const_1_0(%rip), %xmm3
    minsd %xmm3, %xmm6
    
    mov %r13, %rax
    add $4, %rax
    imul $7, %rax
    add $1, %rax
    movsd (%rsi, %rax, 8), %xmm0
    
    mov %r13, %rax
    add $2, %rax
    imul $7, %rax
    add $1, %rax
    movsd (%rsi, %rax, 8), %xmm1
    
    comisd %xmm1, %xmm0
    jae .L_else
    
    movsd const_0_75(%rip), %xmm7
    subsd %xmm5, %xmm7
    movsd const_0_5(%rip), %xmm8
    divsd %xmm8, %xmm7
    
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm7
    movsd const_1_0(%rip), %xmm3
    minsd %xmm3, %xmm7
    
    maxsd %xmm7, %xmm6
    jmp .L_endif
    
.L_else:
    movsd const_1_0(%rip), %xmm6
    
.L_endif:
    minsd %xmm6, %xmm10
    
    inc %r13
    jmp .L_ii_loop
    
.L_ii_end:
    mov %r12, %rax
    imul $8, %rax
    movsd %xmm10, (%rdx, %rax, 1)
    
    inc %r12
    jmp .L_i_loop
    
.L_end:
    pop %r13
    pop %r12
    ret

.section .rodata
const_1_0: .double 1.0
const_0_85: .double 0.85
const_0_75: .double 0.75
const_0_5: .double 0.5
const_0_1: .double 0.1
const_1e_99: .double 1e-99
