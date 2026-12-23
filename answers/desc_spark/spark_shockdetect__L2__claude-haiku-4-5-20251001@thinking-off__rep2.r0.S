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
    
    /* Save parameters */
    mov %rdi, %r12           /* n */
    mov %rsi, %r13           /* q */
    movsd %xmm0, 8(%rsp)     /* tiny */
    mov %rdx, %r14           /* shock */
    
    /* Loop over cells i = 0 to n-1 */
    xor %r15, %r15           /* i = 0 */
    
.loop_i:
    cmp %r12, %r15
    jge .done
    
    /* Compute offsets for cells i-1, i, i+1 */
    lea -1(%r15), %rax       /* i-1 */
    imul $56, %rax           /* 7*8 bytes per cell */
    add $56, %rax            /* Adjust for q[-1] start */
    
    mov %r15, %rbx
    imul $56, %rbx           /* 7*8 bytes per cell */
    add $56, %rbx
    
    lea 1(%r15), %rcx        /* i+1 */
    imul $56, %rcx           /* 7*8 bytes per cell */
    add $56, %rcx
    
    /* Load data for three cells */
    /* Cell i-1: rho, u, p, gamma */
    movsd (%r13, %rax), %xmm1
    movsd 8(%r13, %rax), %xmm4
    movsd 32(%r13, %rax), %xmm7
    movsd 40(%r13, %rax), %xmm10
    
    /* Cell i */
    movsd (%r13, %rbx), %xmm2
    movsd 8(%r13, %rbx), %xmm5
    movsd 32(%r13, %rbx), %xmm8
    movsd 40(%r13, %rbx), %xmm11
    
    /* Cell i+1 */
    movsd (%r13, %rcx), %xmm3
    movsd 8(%r13, %rcx), %xmm6
    movsd 32(%r13, %rcx), %xmm9
    movsd 40(%r13, %rcx), %xmm12
    
    movsd 8(%rsp), %xmm0     /* tiny */
    
    /* Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny)) */
    maxsd %xmm0, %xmm1
    mulsd %xmm10, %xmm7
    divsd %xmm1, %xmm7
    sqrtsd %xmm7, %xmm7
    
    /* Compute c_i = sqrt(gamma_i * p_i / max(rho_i, tiny)) */
    maxsd %xmm0, %xmm2
    mulsd %xmm11, %xmm8
    divsd %xmm2, %xmm8
    sqrtsd %xmm8, %xmm8
    
    /* Compute c_{i+1} = sqrt(gamma_{i+1} * p_{i+1} / max(rho_{i+1}, tiny)) */
    movsd 8(%rsp), %xmm0
    maxsd %xmm0, %xmm3
    mulsd %xmm12, %xmm9
    divsd %xmm3, %xmm9
    sqrtsd %xmm9, %xmm9
    
    /* p_min = min(p_{i-1}, p_i, p_{i+1}) */
    movsd (%r13, %rax), %xmm0
    movsd 32(%r13, %rax), %xmm1
    movsd 32(%r13, %rbx), %xmm2
    movsd 32(%r13, %rcx), %xmm3
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1      /* p_min in xmm1 */
    
    /* c_min = min(c_{i-1}, c_i, c_{i+1}) */
    minsd %xmm8, %xmm7
    minsd %xmm9, %xmm7      /* c_min in xmm7 */
    
    /* D_i = 0.5 * (u_{i+1} - u_{i-1}) */
    movsd 8(%r13, %rax), %xmm2
    movsd 8(%r13, %rcx), %xmm3
    subsd %xmm2, %xmm3
    mulsd $0.5, %xmm3       /* D_i in xmm3 */
    
    /* G_i = |0.5 * (p_{i+1} - p_{i-1})| */
    movsd 32(%r13, %rax), %xmm2
    movsd 32(%r13, %rcx), %xmm4
    subsd %xmm2, %xmm4
    mulsd $0.5, %xmm4
    movsd $-0.0, %xmm0
    andnpd %xmm4, %xmm0
    movsd %xmm0, %xmm4      /* G_i in xmm4 */
    
    /* Threshold values */
    movsd $0.5, %xmm0
    mulsd %xmm1, %xmm0      /* 0.5 * p_min */
    movsd $-0.1, %xmm1
    mulsd %xmm7, %xmm1      /* -0.1 * c_min */
    
    /* Check G_i >= 0.5*p_min */
    cmpnltsd %xmm0, %xmm4
    movq %xmm4, %r8
    test %r8, %r8
    jz .not_shock
    
    /* Check D_i <= -0.1*c_min */
    cmpngtsd %xmm1, %xmm3
    movq %xmm3, %r8
    test %r8, %r8
    jz .not_shock
    
    /* Both conditions met */
    movq $1, (%r14, %r15, 8)
    jmp .next_i
    
.not_shock:
    movq $0, (%r14, %r15, 8)
    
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
