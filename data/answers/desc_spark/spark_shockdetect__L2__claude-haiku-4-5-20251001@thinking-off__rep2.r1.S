.data
.align 8
const_0_5: .double 0.5
const_neg0_1: .double -0.1
const_neg0_0: .double -0.0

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
    
    /* Load tiny */
    movsd 8(%rsp), %xmm0     /* tiny */
    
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
    
    /* Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny)) */
    maxsd %xmm0, %xmm1
    movsd %xmm7, %xmm13
    mulsd %xmm10, %xmm13
    divsd %xmm1, %xmm13
    sqrtsd %xmm13, %xmm13
    
    /* Compute c_i = sqrt(gamma_i * p_i / max(rho_i, tiny)) */
    maxsd %xmm0, %xmm2
    movsd %xmm8, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm2, %xmm14
    sqrtsd %xmm14, %xmm14
    
    /* Compute c_{i+1} = sqrt(gamma_{i+1} * p_{i+1} / max(rho_{i+1}, tiny)) */
    maxsd %xmm0, %xmm3
    movsd %xmm9, %xmm15
    mulsd %xmm12, %xmm15
    divsd %xmm3, %xmm15
    sqrtsd %xmm15, %xmm15
    
    /* p_min = min(p_{i-1}, p_i, p_{i+1}) */
    movsd 32(%r13, %rax), %xmm1
    movsd 32(%r13, %rbx), %xmm2
    movsd 32(%r13, %rcx), %xmm3
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1      /* p_min in xmm1 */
    
    /* c_min = min(c_{i-1}, c_i, c_{i+1}) */
    movsd %xmm13, %xmm7
    minsd %xmm14, %xmm7
    minsd %xmm15, %xmm7     /* c_min in xmm7 */
    
    /* D_i = 0.5 * (u_{i+1} - u_{i-1}) */
    movsd 8(%r13, %rax), %xmm2
    movsd 8(%r13, %rcx), %xmm3
    subsd %xmm2, %xmm3
    movsd const_0_5(%rip), %xmm0
    mulsd %xmm0, %xmm3      /* D_i in xmm3 */
    
    /* G_i = |0.5 * (p_{i+1} - p_{i-1})| */
    movsd 32(%r13, %rax), %xmm2
    movsd 32(%r13, %rcx), %xmm4
    subsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4      /* 0.5 * (p_{i+1} - p_{i-1}) */
    
    /* Take absolute value */
    movsd const_neg0_0(%rip), %xmm0
    andnpd %xmm4, %xmm0
    movsd %xmm0, %xmm4      /* G_i in xmm4 */
    
    /* Threshold values */
    movsd const_0_5(%rip), %xmm0
    movsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2      /* 0.5 * p_min */
    
    movsd const_neg0_1(%rip), %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm0, %xmm1      /* -0.1 * c_min */
    
    /* Check G_i >= 0.5*p_min */
    cmpsd $2, %xmm2, %xmm4  /* less than becomes 0, greater or equal becomes -1 */
    movq %xmm4, %r8
    test %r8, %r8
    jz .not_shock
    
    /* Check D_i <= -0.1*c_min */
    cmpsd $2, %xmm1, %xmm3  /* less than becomes 0, greater or equal becomes -1 */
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
