.section .text
.globl spark_shockdetect

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * 
 * rdi = n
 * rsi = q (pointer to array)
 * xmm0 = tiny (already in xmm0 from calling convention)
 * rdx = shock (pointer to output array)
 */

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = q */
    mov %rdx, %rbx           /* rbx = shock */
    movsd %xmm0, -8(%rsp)    /* store tiny on stack */
    sub $8, %rsp
    
    test %r12, %r12
    jle .L_end
    
    xor %r8, %r8             /* r8 = i (loop counter) */
    
.L_loop:
    cmp %r8, %r12
    jle .L_end
    
    /* Calculate indices for cells i-1, i, i+1 */
    mov %r8, %r9
    dec %r9                  /* r9 = i-1 */
    mov %r8, %r10            /* r10 = i */
    mov %r8, %r11
    inc %r11                 /* r11 = i+1 */
    
    /* q[7*(idx+1) + field] gets cell idx */
    /* Cell i-1: q[7*i + field] */
    lea (%r13), %rax
    mov %r9, %rcx
    add $1, %rcx             /* (i-1+1) = i */
    imul $56, %rcx           /* 7*8*i */
    
    /* Get pressure and density for i-1 */
    movsd 32(%rax, %rcx), %xmm1      /* p_{i-1} at offset 4*8 */
    movsd 0(%rax, %rcx), %xmm2       /* rho_{i-1} at offset 0 */
    movsd 8(%rax, %rcx), %xmm3       /* u_{i-1} at offset 1*8 */
    movsd 40(%rax, %rcx), %xmm4      /* gamma_{i-1} at offset 5*8 */
    
    /* Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny)) */
    movsd -8(%rbp), %xmm5            /* load tiny */
    maxsd %xmm2, %xmm5               /* max(rho_{i-1}, tiny) */
    movsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6               /* gamma * p */
    divsd %xmm5, %xmm6               /* (gamma * p) / max(rho, tiny) */
    sqrtsd %xmm6, %xmm6              /* c_{i-1} */
    
    movsd %xmm1, -16(%rbp)           /* save p_{i-1} */
    movsd %xmm6, -24(%rbp)           /* save c_{i-1} */
    movsd %xmm3, -32(%rbp)           /* save u_{i-1} */
    
    /* Get pressure and density for i */
    mov %r10, %rcx
    add $1, %rcx
    imul $56, %rcx
    
    movsd 32(%rax, %rcx), %xmm1      /* p_i */
    movsd 0(%rax, %rcx), %xmm2       /* rho_i */
    movsd 8(%rax, %rcx), %xmm3       /* u_i */
    movsd 40(%rax, %rcx), %xmm4      /* gamma_i */
    
    movsd -8(%rbp), %xmm5
    maxsd %xmm2, %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    divsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm6              /* c_i */
    
    movsd %xmm1, -40(%rbp)           /* save p_i */
    movsd %xmm6, -48(%rbp)           /* save c_i */
    movsd %xmm3, -56(%rbp)           /* save u_i */
    
    /* Get pressure and density for i+1 */
    mov %r11, %rcx
    add $1, %rcx
    imul $56, %rcx
    
    movsd 32(%rax, %rcx), %xmm1      /* p_{i+1} */
    movsd 0(%rax, %rcx), %xmm2       /* rho_{i+1} */
    movsd 8(%rax, %rcx), %xmm3       /* u_{i+1} */
    movsd 40(%rax, %rcx), %xmm4      /* gamma_{i+1} */
    
    movsd -8(%rbp), %xmm5
    maxsd %xmm2, %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    divsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm6              /* c_{i+1} */
    
    movsd %xmm1, -64(%rbp)           /* save p_{i+1} */
    movsd %xmm6, -72(%rbp)           /* save c_{i+1} */
    movsd %xmm3, -80(%rbp)           /* save u_{i+1} */
    
    /* Compute p_min = min(p_{i-1}, p_i, p_{i+1}) */
    movsd -16(%rbp), %xmm1           /* p_{i-1} */
    movsd -40(%rbp), %xmm2           /* p_i */
    minsd %xmm2, %xmm1
    movsd -64(%rbp), %xmm2           /* p_{i+1} */
    minsd %xmm2, %xmm1
    movsd %xmm1, -88(%rbp)           /* save p_min */
    
    /* Compute c_min = min(c_{i-1}, c_i, c_{i+1}) */
    movsd -24(%rbp), %xmm1           /* c_{i-1} */
    movsd -48(%rbp), %xmm2           /* c_i */
    minsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2           /* c_{i+1} */
    minsd %xmm2, %xmm1
    movsd %xmm1, -96(%rbp)           /* save c_min */
    
    /* Compute D_i = (1/2)(u_{i+1} - u_{i-1}) */
    movsd -80(%rbp), %xmm1           /* u_{i+1} */
    movsd -32(%rbp), %xmm2           /* u_{i-1} */
    subsd %xmm2, %xmm1
    movsd .L_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -104(%rbp)          /* save D_i */
    
    /* Compute G_i = |(1/2)(p_{i+1} - p_{i-1})| */
    movsd -64(%rbp), %xmm1           /* p_{i+1} */
    movsd -16(%rbp), %xmm2           /* p_{i-1} */
    subsd %xmm2, %xmm1
    movsd .L_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    /* Take absolute value */
    movsd .L_absmask(%rip), %xmm2
    andpd %xmm2, %xmm1
    movsd %xmm1, -112(%rbp)          /* save G_i */
    
    /* Check conditions: G_i >= 0.5 * p_min AND D_i <= -0.1 * c_min */
    movsd -112(%rbp), %xmm1          /* G_i */
    movsd -88(%rbp), %xmm2           /* p_min */
    movsd .L_half(%rip), %xmm3
    mulsd %xmm3, %xmm2               /* 0.5 * p_min */
    
    comisd %xmm2, %xmm1              /* G_i >= 0.5 * p_min? */
    jb .L_not_shock                  /* if G_i < 0.5*p_min, not a shock */
    
    /* Check D_i <= -0.1 * c_min */
    movsd -104(%rbp), %xmm1          /* D_i */
    movsd -96(%rbp), %xmm2           /* c_min */
    movsd .L_neg_tenth(%rip), %xmm3
    mulsd %xmm3, %xmm2               /* -0.1 * c_min */
    
    comisd %xmm1, %xmm2              /* -0.1 * c_min >= D_i (same as D_i <= -0.1 * c_min) */
    jbe .L_not_shock                 /* if D_i > -0.1*c_min, not a shock */
    
    /* Both conditions met: shock[i] = 1 */
    mov $1, %rax
    mov %rax, (%rbx, %r8, 8)
    jmp .L_next_iter
    
.L_not_shock:
    /* shock[i] = 0 */
    mov $0, %rax
    mov %rax, (%rbx, %r8, 8)
    
.L_next_iter:
    inc %r8
    jmp .L_loop
    
.L_end:
    add $8, %rsp
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.L_half:
    .double 0.5
.L_neg_tenth:
    .double -0.1
.L_absmask:
    .quad 0x7fffffffffffffff
