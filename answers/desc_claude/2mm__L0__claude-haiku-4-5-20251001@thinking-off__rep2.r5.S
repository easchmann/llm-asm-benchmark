.globl mm2
.type mm2, @function

mm2:
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp
    
    movsd %xmm0, -8(%rbp)    /* alpha */
    movsd %xmm1, -16(%rbp)   /* beta */
    
    mov 8(%rbp), %r10        /* B */
    mov 16(%rbp), %r11       /* C */
    mov 24(%rbp), %r12       /* D */
    
    /* First loop: tmp = alpha * A * B */
    xor %rax, %rax           /* i = 0 */
    
loop1_i:
    cmp %rdi, %rax
    jge loop1_i_end
    
    xor %rbx, %rbx           /* j = 0 */
    
loop1_j:
    cmp %rsi, %rbx
    jge loop1_j_end
    
    xorpd %xmm2, %xmm2       /* sum = 0 */
    xor %r13, %r13           /* k = 0 */
    
loop1_k:
    cmp %rdx, %r13
    jge loop1_k_end
    
    mov %rax, %r14
    imul %rdx, %r14
    add %r13, %r14
    movsd (%r9,%r14,8), %xmm3
    
    mov %r13, %r14
    imul %rsi, %r14
    add %rbx, %r14
    movsd (%r10,%r14,8), %xmm4
    
    movsd -8(%rbp), %xmm5
    mulsd %xmm5, %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r13
    jmp loop1_k
    
loop1_k_end:
    mov %rax, %r14
    imul %rsi, %r14
    add %rbx, %r14
    movsd %xmm2, (%r8,%r14,8)
    
    inc %rbx
    jmp loop1_j
    
loop1_j_end:
    inc %rax
    jmp loop1_i
    
loop1_i_end:
    
    /* Second loop */
    xor %rax, %rax           /* i = 0 */
    
loop2_i:
    cmp %rdi, %rax
    jge loop2_i_end
    
    xor %rbx, %rbx           /* j = 0 */
    
loop2_j:
    cmp %rcx, %rbx
    jge loop2_j_end
    
    mov %rax, %r14
    imul %rcx, %r14
    add %rbx, %r14
    movsd (%r12,%r14,8), %xmm2
    
    movsd -16(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    xor %r13, %r13           /* k = 0 */
    
loop2_k:
    cmp %rsi, %r13
    jge loop2_k_end
    
    mov %rax, %r14
    imul %rsi, %r14
    add %r13, %r14
    movsd (%r8,%r14,8), %xmm4
    
    mov %r13, %r14
    imul %rcx, %r14
    add %rbx, %r14
    movsd (%r11,%r14,8), %xmm5
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    inc %r13
    jmp loop2_k
    
loop2_k_end:
    mov %rax, %r14
    imul %rcx, %r14
    add %rbx, %r14
    movsd %xmm2, (%r12,%r14,8)
    
    inc %rbx
    jmp loop2_j
    
loop2_j_end:
    inc %rax
    jmp loop2_i
    
loop2_i_end:
    
    mov %rbp, %rsp
    pop %rbp
    ret
