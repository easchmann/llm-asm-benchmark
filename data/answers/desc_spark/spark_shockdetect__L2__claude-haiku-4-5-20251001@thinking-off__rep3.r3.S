.section .text
.globl spark_shockdetect

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    
    movsd %xmm0, -8(%rbp)
    
    test %rdi, %rdi
    jle .L_end
    
    xor %r8, %r8
    
.L_loop:
    cmp %r8, %rdi
    jge .L_end
    
    /* Cell i-1: offset = i*56 */
    mov %r8, %rax
    imul $56, %rax
    
    movsd (%rsi, %rax), %xmm1
    movsd 8(%rsi, %rax), %xmm2
    movsd 32(%rsi, %rax), %xmm3
    movsd 40(%rsi, %rax), %xmm4
    
    movsd %xmm3, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    
    movsd -8(%rbp), %xmm5
    maxsd %xmm1, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6
    divsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm6
    movsd %xmm6, -32(%rbp)
    
    /* Cell i: offset = (i+1)*56 */
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%rsi, %rax), %xmm1
    movsd 8(%rsi, %rax), %xmm2
    movsd 32(%rsi, %rax), %xmm3
    movsd 40(%rsi, %rax), %xmm4
    
    movsd %xmm3, -40(%rbp)
    movsd %xmm2, -48(%rbp)
    
    movsd -8(%rbp), %xmm5
    maxsd %xmm1, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6
    divsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm6
    movsd %xmm6, -56(%rbp)
    
    /* Cell i+1: offset = (i+2)*56 */
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    
    movsd (%rsi, %rax), %xmm1
    movsd 8(%rsi, %rax), %xmm2
    movsd 32(%rsi, %rax), %xmm3
    movsd 40(%rsi, %rax), %xmm4
    
    movsd %xmm3, -64(%rbp)
    movsd %xmm2, -72(%rbp)
    
    movsd -8(%rbp), %xmm5
    maxsd %xmm1, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6
    divsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm6
    movsd %xmm6, -80(%rbp)
    
    /* p_min */
    movsd -16(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    minsd %xmm2, %xmm1
    movsd -64(%rbp), %xmm2
    minsd %xmm2, %xmm1
    movsd %xmm1, -88(%rbp)
    
    /* c_min */
    movsd -32(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    minsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2
    minsd %xmm2, %xmm1
    movsd %xmm1, -96(%rbp)
    
    /* D_i */
    movsd -72(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd .L_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -104(%rbp)
    
    /* G_i */
    movsd -64(%rbp), %xmm1
    movsd -16(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd .L_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd .L_absmask(%rip), %xmm2
    andpd %xmm2, %xmm1
    movsd %xmm1, -112(%rbp)
    
    /* Condition 1: G_i >= 0.5 * p_min */
    movsd -112(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    movsd .L_half(%rip), %xmm3
    mulsd %xmm3, %xmm2
    
    xor %r9, %r9
    
    comisd %xmm2, %xmm1
    jb .L_store_shock
    
    /* Condition 2: D_i <= -0.1 * c_min */
    movsd -104(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    movsd .L_neg_tenth(%rip), %xmm3
    mulsd %xmm3, %xmm2
    
    comisd %xmm1, %xmm2
    jb .L_store_shock
    
    mov $1, %r9
    
.L_store_shock:
    mov %r9, (%rdx, %r8, 8)
    
    inc %r8
    jmp .L_loop
    
.L_end:
    mov %rbp, %rsp
    pop %rbp
    ret

.section .data
.L_half:
    .double 0.5
.L_neg_tenth:
    .double -0.1
.L_absmask:
    .quad 0x7fffffffffffffff
