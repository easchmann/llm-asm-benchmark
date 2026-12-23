.data
.align 8
const_0_5: .double 0.5
const_neg0_1: .double -0.1

.text
.globl spark_shockdetect

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    mov %rdi, %r12           /* n */
    mov %rsi, %r13           /* q */
    movsd %xmm0, 8(%rsp)     /* tiny */
    mov %rdx, %r14           /* shock */
    
    xor %r15, %r15           /* i = 0 */
    
.loop_i:
    cmp %r12, %r15
    jge .done
    
    mov %r15, %rax
    dec %rax
    imul $56, %rax
    
    mov %r15, %rbx
    imul $56, %rbx
    
    mov %r15, %rcx
    inc %rcx
    imul $56, %rcx
    
    movsd 8(%rsp), %xmm0     /* tiny */
    
    movsd (%r13, %rax), %xmm1
    movsd (%r13, %rbx), %xmm2
    movsd (%r13, %rcx), %xmm3
    
    movsd 8(%r13, %rax), %xmm4
    movsd 8(%r13, %rcx), %xmm5
    
    movsd 32(%r13, %rax), %xmm6
    movsd 32(%r13, %rbx), %xmm7
    movsd 32(%r13, %rcx), %xmm8
    
    movsd 40(%r13, %rax), %xmm9
    movsd 40(%r13, %rbx), %xmm10
    movsd 40(%r13, %rcx), %xmm11
    
    /* c_{i-1} */
    movsd %xmm1, %xmm12
    maxsd %xmm0, %xmm12
    mulsd %xmm6, %xmm9
    divsd %xmm12, %xmm9
    sqrtsd %xmm9, %xmm9
    
    /* c_i */
    movsd %xmm2, %xmm12
    maxsd %xmm0, %xmm12
    mulsd %xmm7, %xmm10
    divsd %xmm12, %xmm10
    sqrtsd %xmm10, %xmm10
    
    /* c_{i+1} */
    movsd %xmm3, %xmm12
    maxsd %xmm0, %xmm12
    mulsd %xmm8, %xmm11
    divsd %xmm12, %xmm11
    sqrtsd %xmm11, %xmm11
    
    /* p_min */
    movsd %xmm6, %xmm12
    minsd %xmm7, %xmm12
    minsd %xmm8, %xmm12
    
    /* c_min */
    minsd %xmm10, %xmm9
    minsd %xmm11, %xmm9
    
    /* D_i */
    subsd %xmm4, %xmm5
    movsd const_0_5(%rip), %xmm0
    mulsd %xmm0, %xmm5
    
    /* G_i */
    movsd %xmm8, %xmm1
    subsd %xmm6, %xmm1
    mulsd %xmm0, %xmm1
    
    /* abs(G_i) */
    movq $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    andpd %xmm0, %xmm1
    
    /* 0.5 * p_min */
    movsd const_0_5(%rip), %xmm0
    mulsd %xmm12, %xmm0
    
    /* -0.1 * c_min */
    movsd const_neg0_1(%rip), %xmm2
    mulsd %xmm9, %xmm2
    
    /* G_i >= 0.5*p_min? */
    cmpsd $2, %xmm1, %xmm0
    movq %xmm0, %rax
    
    /* D_i <= -0.1*c_min? */
    cmpsd $1, %xmm5, %xmm2
    movq %xmm2, %rbx
    
    and %rbx, %rax
    
    movq $0, (%r14, %r15, 8)
    jz .next_i
    movq $1, (%r14, %r15, 8)
    
.next_i:
    inc %r15
    jmp .loop_i
    
.done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
