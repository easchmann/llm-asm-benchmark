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
    sub $128, %rsp            /* Allocate stack space, maintains 16-byte alignment */
    
    movsd %xmm0, -8(%rbp)     /* store tiny at rbp-8 */
    
    test %rdi, %rdi
    jle .L_end
    
    xor %r8, %r8              /* r8 = i (loop counter) */
    
.L_loop:
    cmp %r8, %rdi
    jge .L_end
    
    /* Calculate cell indices and load data for i-1, i, i+1 */
    
    /* Cell i-1: offset = (i-1+1)*56 = i*56 */
    mov %r8, %rax
    imul $56, %rax
    
    movsd (%rsi, %rax), %xmm1       /* rho_{i-1} */
    movsd 8(%rsi, %rax), %xmm2      /* u_{i-1} */
    movsd 32(%rsi, %rax), %xmm3     /* p_{i-1} */
    movsd 40(%rsi, %rax), %xmm4     /* gamma_{i-1} */
    
    movsd %xmm3, -16(%rbp)          /* save p_{i-1} */
    movsd %xmm2, -24(%rbp)          /* save u_{i-1} */
    
    /* Compute c_{i-1} = sqrt(gamma * p / max(rho, tiny)) */
    movsd -8(%rbp), %xmm5           /* tiny */
    maxsd %xmm1, %xmm5              /* max(rho, tiny) */
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6              /* gamma * p */
    divsd %xmm5, %xmm6              /* (gamma * p) / max(rho, tiny) */
    sqrtsd %xmm6, %xmm6             /* c_{i-1} */
    movsd %xmm6, -32(%rbp)          /* save c_{i-1} */
    
    /* Cell i: offset = (i+1)*56 */
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%rsi, %rax), %xmm1       /* rho_i */
    movsd 8(%rsi, %rax), %xmm2      /* u_i */
    movsd 32(%rsi, %rax), %xmm3     /* p_i */
    movsd 40(%rsi, %rax), %xmm4     /* gamma_i */
    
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
    
    /* Cell i+1: offset = (i+2)*56 */
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    
    movsd (%rsi, %rax), %xmm1       /* rho_{i+1} */
    movsd 8(%rsi, %rax), %xmm2      /* u_{i+1} */
    movsd 32(%rsi, %rax), %xmm3     /* p_{i+1} */
    movsd 40(%rsi, %rax), %xmm4     /* gamma_{i+1} */
    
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
    
    /* Compute p_min = min(p_{i-1}, p_i, p_{i+1}) */
    movsd -16(%rbp), %xmm1          /* p_{i-1} */
    movsd -40(%rbp), %xmm2          /* p_i */
    minsd %xmm2, %xmm1
    movsd -64(%rbp), %xmm2          /* p_{i+1} */
    minsd %xmm2, %xmm1
    movsd %xmm1, -88(%rbp)          /* save p_min */
    
    /* Compute c_min = min(c_{i-1}, c_i, c_{i+1}) */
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
    
    /* Take absolute value using andpd with sign bit mask */
    movsd .L_absmask(%rip), %xmm2
    andpd %xmm2, %xmm1
    movsd %xmm1, -112(%rbp)         /* save G_i */
    
    /* Check condition 1: G_i >= 0.5 * p_min */
    movsd -112(%rbp), %xmm1         /* G_i */
    movsd -88(%rbp), %xmm2          /* p_min */
    movsd .L_half(%rip), %xmm3
    mulsd %xmm3, %xmm2              /* 0.5 * p_min */
    
    comisd %xmm2, %xmm1             /* Compare G_i >= 0.5 * p_min */
    jb .L_not_shock                 /* if G_i < 0.5*p_min, jump to not_shock */
    
    /* Check condition 2: D_i <= -0.1 * c_min */
    movsd -104(%rbp), %xmm1         /* D_i */
    movsd -96(%rbp), %xmm2          /* c_min */
    movsd .L_neg_tenth(%rip), %xmm3
    mulsd %xmm3, %xmm2              /* -0.1 * c_min */
    
    comisd %xmm1, %xmm2             /* Compare -0.1*c_min >= D_i (i.e., D_i <= -0.1*c_min) */
    jbe .L_not_shock                /* if -0.1*c_min < D_i, jump (not satisfied) */
    
    /* Both conditions met: shock[i] = 1 */
    mov $1, %rax
    mov %rax, (%rdx, %r8, 8)
    jmp .L_next_iter
    
.L_not_shock:
    /* shock[i] = 0 */
    mov $0, %rax
    mov %rax, (%rdx, %r8, 8)
    
.L_next_iter:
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
