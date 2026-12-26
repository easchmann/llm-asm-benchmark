/* Shock detector implementation for spark_shockdetect
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * 
 * Arguments (System V x86-64 calling convention):
 * rdi = n (number of cells)
 * rsi = q (pointer to primitive state)
 * xmm0 = tiny (passed in xmm0 as first FP arg)
 * rdx = shock (output array)
 */

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    
    /* Save arguments in callee-save space */
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = q */
    movsd %xmm0, -64(%rbp)   /* stack offset -64: tiny */
    mov %rdx, %r14           /* r14 = shock */
    
    xor %r15, %r15           /* r15 = i (loop counter) */
    
    /* Main loop over cells i = 0 to n-1 */
.Lloop_i:
    cmp %r15, %r12
    jle .Ldone
    
    /* Load cell data for cells i-1, i, i+1
     * Memory layout: q[7*(j+1)+k] for cell j, component k
     * So for cells -1, 0, 1, ... we access:
     * Cell -1: indices 0-6
     * Cell 0: indices 7-13
     * Cell 1: indices 14-20
     * For cell i: indices 7*(i+1) to 7*(i+1)+6
     */
    
    /* Indices in q array (in doubles):
     * Cell i-1: 7*i
     * Cell i:   7*(i+1)
     * Cell i+1: 7*(i+2)
     */
    
    mov %r15, %rax
    imul $7, %rax            /* offset for cell i-1 */
    mov %rax, %rbx           /* rbx = offset for i-1 */
    
    mov %r15, %rax
    add $1, %rax
    imul $7, %rax            /* offset for cell i */
    mov %rax, %rcx           /* rcx = offset for i */
    
    mov %r15, %rax
    add $2, %rax
    imul $7, %rax            /* offset for cell i+1 */
    mov %rax, %r8            /* r8 = offset for i+1 */
    
    /* Load values (offset is in doubles, so multiply by 8 for bytes) */
    /* Cell i-1 */
    movsd (%r13, %rbx, 8), %xmm1    /* rho_{i-1} */
    movsd 8(%r13, %rbx, 8), %xmm2   /* u_{i-1} */
    movsd 32(%r13, %rbx, 8), %xmm3  /* p_{i-1} */
    movsd 40(%r13, %rbx, 8), %xmm4  /* gamma_{i-1} */
    
    /* Cell i */
    movsd (%r13, %rcx, 8), %xmm5    /* rho_i */
    movsd 8(%r13, %rcx, 8), %xmm6   /* u_i */
    movsd 32(%r13, %rcx, 8), %xmm7  /* p_i */
    movsd 40(%r13, %rcx, 8), %xmm8  /* gamma_i */
    
    /* Cell i+1 */
    movsd (%r13, %r8, 8), %xmm9     /* rho_{i+1} */
    movsd 8(%r13, %r8, 8), %xmm10   /* u_{i+1} */
    movsd 32(%r13, %r8, 8), %xmm11  /* p_{i+1} */
    movsd 40(%r13, %r8, 8), %xmm12  /* gamma_{i+1} */
    
    /* Stack layout (from -64 upward):
     * -64: tiny
     * -56: c_{i-1}
     * -48: c_i
     * -40: c_{i+1}
     * -32: p_min
     * -24: c_min
     * -16: D_i
     * -8:  G_i
     */
    
    movsd -64(%rbp), %xmm0   /* load tiny */
    
    /* Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny)) */
    movsd %xmm1, %xmm13     /* rho_{i-1} */
    maxsd %xmm0, %xmm13     /* max(rho_{i-1}, tiny) */
    movsd %xmm4, %xmm14     /* gamma_{i-1} */
    mulsd %xmm3, %xmm14     /* * p_{i-1} */
    divsd %xmm13, %xmm14    /* / max(rho_{i-1}, tiny) */
    sqrtsd %xmm14, %xmm14   /* sqrt */
    movsd %xmm14, -56(%rbp) /* save c_{i-1} */
    
    /* Compute c_i = sqrt(gamma_i * p_i / max(rho_i, tiny)) */
    movsd %xmm5, %xmm13     /* rho_i */
    maxsd %xmm0, %xmm13     /* max(rho_i, tiny) */
    movsd %xmm8, %xmm14     /* gamma_i */
    mulsd %xmm7, %xmm14     /* * p_i */
    divsd %xmm13, %xmm14    /* / max(rho_i, tiny) */
    sqrtsd %xmm14, %xmm14   /* sqrt */
    movsd %xmm14, -48(%rbp) /* save c_i */
    
    /* Compute c_{i+1} = sqrt(gamma_{i+1} * p_{i+1} / max(rho_{i+1}, tiny)) */
    movsd %xmm9, %xmm13     /* rho_{i+1} */
    maxsd %xmm0, %xmm13     /* max(rho_{i+1}, tiny) */
    movsd %xmm12, %xmm14    /* gamma_{i+1} */
    mulsd %xmm11, %xmm14    /* * p_{i+1} */
    divsd %xmm13, %xmm14    /* / max(rho_{i+1}, tiny) */
    sqrtsd %xmm14, %xmm14   /* sqrt */
    movsd %xmm14, -40(%rbp) /* save c_{i+1} */
    
    /* Compute p_min = min(p_{i-1}, p_i, p_{i+1}) */
    movsd %xmm3, %xmm13     /* p_{i-1} */
    minsd %xmm7, %xmm13     /* min(p_{i-1}, p_i) */
    minsd %xmm11, %xmm13    /* min(..., p_{i+1}) */
    movsd %xmm13, -32(%rbp) /* save p_min */
    
    /* Compute c_min = min(c_{i-1}, c_i, c_{i+1}) */
    movsd -56(%rbp), %xmm13 /* c_{i-1} */
    movsd -48(%rbp), %xmm14 /* c_i */
    minsd %xmm14, %xmm13    /* min(c_{i-1}, c_i) */
    movsd -40(%rbp), %xmm14 /* c_{i+1} */
    minsd %xmm14, %xmm13    /* min(..., c_{i+1}) */
    movsd %xmm13, -24(%rbp) /* save c_min */
    
    /* Compute D_i = (1/2)(u_{i+1} - u_{i-1}) */
    movsd %xmm10, %xmm13    /* u_{i+1} */
    subsd %xmm2, %xmm13     /* u_{i+1} - u_{i-1} */
    mulsd .Lhalf(%rip), %xmm13  /* * 0.5 */
    movsd %xmm13, -16(%rbp) /* save D_i */
    
    /* Compute G_i = |(1/2)(p_{i+1} - p_{i-1})| */
    movsd %xmm11, %xmm13    /* p_{i+1} */
    subsd %xmm3, %xmm13     /* p_{i+1} - p_{i-1} */
    mulsd .Lhalf(%rip), %xmm13  /* * 0.5 */
    /* Take absolute value */
    movsd .Lsign_mask(%rip), %xmm14
    andpd %xmm14, %xmm13    /* clear sign bit */
    movsd %xmm13, -8(%rbp)  /* save G_i */
    
    /* Check conditions for shock detection
     * shock_i = 1 if (G_i >= 0.5 * p_min) AND (D_i <= -0.1 * c_min)
     * else shock_i = 0
     */
    
    movsd -8(%rbp), %xmm1   /* G_i */
    movsd -32(%rbp), %xmm2  /* p_min */
    mulsd .Lhalf(%rip), %xmm2   /* 0.5 * p_min */
    
    movsd -16(%rbp), %xmm3  /* D_i */
    movsd -24(%rbp), %xmm4  /* c_min */
    mulsd .Lneg_0_1(%rip), %xmm4   /* -0.1 * c_min */
    
    xor %rax, %rax          /* default shock_i = 0 */
    
    /* Check G_i >= 0.5 * p_min */
    comisd %xmm2, %xmm1
    jb .Lno_shock_i
    
    /* Check D_i <= -0.1 * c_min */
    comisd %xmm4, %xmm3
    ja .Lno_shock_i
    
    mov $1, %rax            /* shock_i = 1 */
    
.Lno_shock_i:
    /* Store shock[i] = rax */
    mov %rax, (%r14, %r15, 8)
    
    /* Next iteration */
    inc %r15
    jmp .Lloop_i
    
.Ldone:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Lhalf:
    .double 0.5
.Lneg_0_1:
    .double -0.1
.Lsign_mask:
    .quad 0x7FFFFFFFFFFFFFFF
