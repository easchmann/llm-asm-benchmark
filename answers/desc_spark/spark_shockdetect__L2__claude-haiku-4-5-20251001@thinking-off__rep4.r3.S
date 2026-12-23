.globl spark_shockdetect

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * rdi = n
 * rsi = q (pointer to double array)
 * xmm0 = tiny
 * rdx = shock (pointer to long array)
 */

spark_shockdetect:
    push %rbx
    push %r12
    sub $32, %rsp
    movsd %xmm0, 8(%rsp)       /* Save tiny */
    
    test %rdi, %rdi
    jle .Lend
    
    xor %r8, %r8                /* r8 = i (loop counter) */
    
.Lloop:
    cmp %r8, %rdi
    jle .Lend
    
    /* Cell indices: for cell i, use q[7*(i+1)+v] where v is the offset within the cell */
    /* Cell i-1 is at index i, cell i is at index i+1, cell i+1 is at index i+2 */
    
    mov %r8, %r9
    add $1, %r9                /* r9 = i+1 */
    
    movsd 8(%rsp), %xmm0       /* tiny */
    
    /* Load cell i-1 data */
    mov %r9, %rax
    dec %rax                   /* rax = i */
    imul $7, %rax              /* rax = 7*i */
    lea (%rsi,%rax,8), %r10    /* r10 = &q[7*i] (cell i-1) */
    movsd (%r10), %xmm1        /* rho_{i-1} */
    movsd 8(%r10), %xmm2       /* u_{i-1} */
    movsd 32(%r10), %xmm3      /* p_{i-1} */
    movsd 40(%r10), %xmm4      /* gamma_{i-1} */
    
    /* Load cell i data */
    mov %r9, %rax              /* rax = i+1 */
    imul $7, %rax              /* rax = 7*(i+1) */
    lea (%rsi,%rax,8), %r10    /* r10 = &q[7*(i+1)] (cell i) */
    movsd (%r10), %xmm5        /* rho_i */
    movsd 8(%r10), %xmm6       /* u_i */
    movsd 32(%r10), %xmm7      /* p_i */
    movsd 40(%r10), %xmm8      /* gamma_i */
    
    /* Load cell i+1 data */
    mov %r9, %rax
    inc %rax                   /* rax = i+2 */
    imul $7, %rax              /* rax = 7*(i+2) */
    lea (%rsi,%rax,8), %r10    /* r10 = &q[7*(i+2)] (cell i+1) */
    movsd (%r10), %xmm9        /* rho_{i+1} */
    movsd 8(%r10), %xmm10      /* u_{i+1} */
    movsd 32(%r10), %xmm11     /* p_{i+1} */
    movsd 40(%r10), %xmm12     /* gamma_{i+1} */
    
    /* Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny)) */
    movsd %xmm1, %xmm13        /* rho_{i-1} */
    maxsd %xmm0, %xmm13        /* max(rho_{i-1}, tiny) */
    movsd %xmm3, %xmm14        /* p_{i-1} */
    mulsd %xmm4, %xmm14        /* gamma_{i-1} * p_{i-1} */
    divsd %xmm13, %xmm14       /* / max(rho_{i-1}, tiny) */
    sqrtsd %xmm14, %xmm14      /* c_{i-1} */
    
    /* Compute c_i = sqrt(gamma_i * p_i / max(rho_i, tiny)) */
    movsd %xmm5, %xmm13        /* rho_i */
    maxsd %xmm0, %xmm13        /* max(rho_i, tiny) */
    movsd %xmm7, %xmm15        /* p_i */
    mulsd %xmm8, %xmm15        /* gamma_i * p_i */
    divsd %xmm13, %xmm15       /* / max(rho_i, tiny) */
    sqrtsd %xmm15, %xmm15      /* c_i */
    
    /* Compute c_{i+1} = sqrt(gamma_{i+1} * p_{i+1} / max(rho_{i+1}, tiny)) */
    movsd %xmm9, %xmm13        /* rho_{i+1} */
    maxsd %xmm0, %xmm13        /* max(rho_{i+1}, tiny) */
    movsd %xmm11, %xmm1        /* p_{i+1} */
    mulsd %xmm12, %xmm1        /* gamma_{i+1} * p_{i+1} */
    divsd %xmm13, %xmm1        /* / max(rho_{i+1}, tiny) */
    sqrtsd %xmm1, %xmm1        /* c_{i+1} */
    
    /* p_min = min(p_{i-1}, p_i, p_{i+1}) */
    movsd %xmm3, %xmm4         /* p_{i-1} */
    minsd %xmm7, %xmm4         /* min(p_{i-1}, p_i) */
    minsd %xmm11, %xmm4        /* min(..., p_{i+1}) = p_min */
    
    /* c_min = min(c_{i-1}, c_i, c_{i+1}) */
    movsd %xmm14, %xmm5        /* c_{i-1} */
    minsd %xmm15, %xmm5        /* min(c_{i-1}, c_i) */
    minsd %xmm1, %xmm5         /* min(..., c_{i+1}) = c_min */
    
    /* D_i = (1/2)(u_{i+1} - u_{i-1}) */
    movsd %xmm10, %xmm8        /* u_{i+1} */
    subsd %xmm2, %xmm8         /* u_{i+1} - u_{i-1} */
    movsd .LC0(%rip), %xmm13
    mulsd %xmm13, %xmm8        /* (1/2) * ... = D_i */
    
    /* G_i = |(1/2)(p_{i+1} - p_{i-1})| */
    movsd %xmm11, %xmm9        /* p_{i+1} */
    subsd %xmm3, %xmm9         /* p_{i+1} - p_{i-1} */
    mulsd %xmm13, %xmm9        /* (1/2) * ... */
    /* Compute absolute value */
    movq %xmm9, %rax
    movabsq $0x7FFFFFFFFFFFFFFF, %r10
    and %r10, %rax
    movq %rax, %xmm9           /* G_i (absolute value) */
    
    /* Check: G_i >= 0.5 * p_min */
    movsd .LC0(%rip), %xmm13   /* 0.5 */
    movsd %xmm4, %xmm14        /* p_min */
    mulsd %xmm13, %xmm14       /* 0.5 * p_min */
    comisd %xmm14, %xmm9
    jb .Lshock_zero            /* if G_i < 0.5*p_min, shock = 0 */
    
    /* Check: D_i <= -0.1 * c_min */
    movsd .LC2(%rip), %xmm13   /* -0.1 */
    movsd %xmm5, %xmm14        /* c_min */
    mulsd %xmm13, %xmm14       /* -0.1 * c_min */
    comisd %xmm14, %xmm8
    ja .Lshock_zero            /* if D_i > -0.1*c_min, shock = 0 */
    
    /* Both conditions true: shock = 1 */
    mov $1, %rax
    jmp .Lstore_shock
    
.Lshock_zero:
    xor %rax, %rax
    
.Lstore_shock:
    mov %rax, (%rdx,%r8,8)
    inc %r8
    jmp .Lloop
    
.Lend:
    add $32, %rsp
    pop %r12
    pop %rbx
    ret

.section .rodata
.LC0:
    .double 0.5
.LC2:
    .double -0.1
