.section .text
.globl spark_shockdetect

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * 
 * rdi = n
 * rsi = q (pointer to array)
 * xmm0 = tiny
 * rdx = shock (pointer to output array)
 */

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    sub $128, %rsp            /* Allocate stack space for local variables */
    
    mov %rdi, %r12            /* r12 = n */
    mov %rsi, %r13            /* r13 = q */
    mov %rdx, %r14            /* r14 = shock */
    movsd %xmm0, -8(%rbp)     /* store tiny at rbp-8 */
    
    test %r12, %r12
    jle .L_end
    
    xor %r8, %r8              /* r8 = i (loop counter) */
    
.L_loop:
    cmp %r8, %r12
    jle .L_end
    
    /* Calculate cell index for i-1 (which is at offset (i-1+1)*56 = i*56) */
    mov %r8, %rcx
    lea -1(%rcx), %rax        /* i-1 */
    add $1, %rax              /* (i-1) + 1 = i */
    imul $56, %rax            /* offset for cell i-1 */
    
    /* Load data for cell i-1 */
    movsd (%r13, %rax), %xmm1       /* rho_{i-1} */
    movsd 8(%r13, %rax), %xmm2      /* u_{i-1} */
    movsd 32(%r13, %rax), %xmm3     /* p_{i-1} */
    movsd 40(%r13, %rax), %xmm4     /* gamma_{i-1} */
    
    movsd %xmm3, -16(%rbp)          /* save p_{i-1} */
    movsd %xmm2, -24(%rbp)          /* save u_{i-1} */
    
    /* Compute c_{i-1} */
    movsd -8(%rbp), %xmm5           /* tiny */
    maxsd %xmm1, %xmm5              /* max(rho, tiny) */
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6              /* gamma * p */
    divsd %xmm5, %xmm6              /* (gamma * p) / max(rho, tiny) */
    sqrtsd %xmm6, %xmm6             /* c_{i-1} */
    movsd %xmm6, -32(%rbp)          /* save c_{i-1} */
    
    /* Load data for cell i */
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r13, %rax), %xmm1       /* rho_i */
    movsd 8(%r13, %rax), %xmm2      /* u_i */
    movsd 32(%r13, %rax), %xmm3     /* p_i */
    movsd 40(%r13, %rax), %xmm4     /* gamma_i */
    
    movsd %xmm3, -40(%rbp)          /* save p_i */
    movsd %xmm2, -48(%rbp)          /* save u_i */
    
    /* Compute c_i */
    movsd -8(%rbp), %xmm5
    maxsd %xmm1, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6
    divsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm6
    movsd %xmm6, -56(%rbp)          /* save c_i */
    
    /* Load data for cell i+1 */
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    
    movsd (%r13, %rax), %xmm1       /* rho_{i+1} */
    movsd 8(%r13, %rax), %xmm2      /* u_{i+1} */
    movsd 32(%r13, %rax), %xmm3     /* p_{i+1} */
    movsd 40(%r13, %rax), %xmm4     /* gamma_{i+1} */
    
    movsd %xmm3, -64(%rbp)          /* save p_{i+1} */
    movsd %xmm2, -72(%rbp)          /* save u_{i+1} */
    
    /* Compute c_{i+1} */
    movsd -8(%rbp), %xmm5
    maxsd %xmm1, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6
    divsd %xmm5, %xmm6
    sqrtsd %xmm6, %xmm6
    movsd %xmm6, -80(%rbp)          /* save c_{i+1} */
    
    /* Compute p_min */
    movsd -16(%rbp), %xmm1          /* p_{i-1} */
    movsd -40(%rbp), %xmm2          /* p_i */
    minsd %xmm2, %xmm1
    movsd -64(%rbp), %xmm2          /* p_{i+1} */
    minsd %xmm2, %xmm1
    movsd %xmm1, -88(%rbp)          /* save p_min */
    
    /* Compute c_min */
    movsd -32(%rbp), %xmm1          /* c_{i-1} */
    movsd -56(%rbp), %xmm2          /* c_i */
    minsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2          /* c_{i+1} */
    minsd %xmm2, %xmm1
    movsd %xmm1, -96(%rbp)          /* save c_min */
    
    /* Compute D_i = (1/2)(u_{i+1} - u_{i-1}) */
    movsd -72(%rbp), %xmm1          /* u_{i+1} */
    movsd -24(%rbp), %xmm2          /* u_{i-1} */
    subsd %xmm2, %xmm1
    movsd .L_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -104(%rbp)         /* save D_i */
    
    /* Compute G_i = |(1/2)(p_{i+1} - p_{i-1})| */
    movsd -64(%rbp), %xmm1          /* p_{i+1} */
    movsd -16(%rbp), %xmm2          /* p_{i-1} */
    subsd %xmm2, %xmm1
    movsd .L_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    /* Take absolute value */
    movsd .L_absmask(%rip), %xmm2
    andpd %xmm2, %xmm1
    movsd %xmm1, -112(%rbp)         /* save G_i */
    
    /* Check condition 1: G_i >= 0.5 * p_min */
    movsd -112(%rbp), %xmm1         /* G_i */
    movsd -88(%rbp), %xmm2          /* p_min */
    movsd .L_half(%rip), %xmm3
    mulsd %xmm3, %xmm2              /* 0.5 * p_min */
    
    comisd %xmm2, %xmm1             /* Compare G_i with 0.5 * p_min */
    jb .L_not_shock                 /* if G_i < 0.5*p_min, jump to not_shock */
    
    /* Check condition 2: D_i <= -0.1 * c_min */
    movsd -104(%rbp), %xmm1         /* D_i */
    movsd -96(%rbp), %xmm2          /* c_min */
    movsd .L_neg_tenth(%rip), %xmm3
    mulsd %xmm3, %xmm2              /* -0.1 * c_min */
    
    comisd %xmm1, %xmm2             /* Compare -0.1*c_min with D_i */
    ja .L_not_shock                 /* if -0.1*c_min > D_i (i.e., D_i < -0.1*c_min), jump */
    
    /* Both conditions met: shock[i] = 1 */
    mov $1, %rax
    mov %rax, (%r14, %r8, 8)
    jmp .L_next_iter
    
.L_not_shock:
    /* shock[i] = 0 */
    mov $0, %rax
    mov %rax, (%r14, %r8, 8)
    
.L_next_iter:
    inc %r8
    jmp .L_loop
    
.L_end:
    add $128, %rsp
    pop %r14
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
