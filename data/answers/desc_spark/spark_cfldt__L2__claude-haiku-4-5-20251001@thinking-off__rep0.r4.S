.text
.globl spark_cfldt

/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 * rdi = n
 * rsi = q (pointer to array)
 * xmm0 = dx
 * xmm1 = cfl
 * 
 * Returns result in xmm0
 */
spark_cfldt:
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    
    /* Save dx and cfl */
    movsd %xmm0, -8(%rbp)       /* [rbp-8] = dx */
    movsd %xmm1, -16(%rbp)      /* [rbp-16] = cfl */
    
    /* Initialize R* = 0 */
    xorpd %xmm2, %xmm2         /* xmm2 = R_star = 0.0 */
    
    /* lambda = 1.0 / dx */
    movsd .LC0(%rip), %xmm3    /* xmm3 = 1.0 */
    divsd %xmm0, %xmm3         /* xmm3 = lambda = 1.0 / dx */
    
    /* Loop counter */
    xor %r8, %r8               /* i = 0 */
    
.loop:
    cmp %r8, %rdi
    jge .loop_end
    
    /* Calculate offset for cell i: 7*i*8 (in bytes) */
    mov %r8, %r9
    imul $56, %r9              /* r9 = 7*i*8 */
    
    /* Load density at q[7*i] */
    movsd (%rsi,%r9), %xmm5    /* xmm5 = rho_i */
    
    /* Load x-velocity at q[7*i+1] */
    movsd 8(%rsi,%r9), %xmm6   /* xmm6 = u_i */
    
    /* Load pressure at q[7*i+4] */
    movsd 32(%rsi,%r9), %xmm7  /* xmm7 = p_i */
    
    /* Load gamma at q[7*i+5] */
    movsd 40(%rsi,%r9), %xmm8  /* xmm8 = gamma_i */
    
    /* Calculate a_i^2 = gamma_i * p_i / rho_i */
    movsd %xmm8, %xmm9
    mulsd %xmm7, %xmm9         /* xmm9 = gamma_i * p_i */
    divsd %xmm5, %xmm9         /* xmm9 = a_i^2 */
    
    /* Calculate sqrt(a_i^2) = a_i */
    sqrtsd %xmm9, %xmm9        /* xmm9 = a_i */
    
    /* Calculate |u_i|: use absolute value */
    movsd %xmm6, %xmm10
    andpd .LC1(%rip), %xmm10   /* xmm10 = |u_i| (clear sign bit) */
    
    /* Calculate s_i = |u_i| + a_i */
    addsd %xmm9, %xmm10        /* xmm10 = s_i */
    
    /* Calculate R_i = s_i * lambda */
    movsd %xmm10, %xmm11
    mulsd %xmm3, %xmm11        /* xmm11 = R_i */
    
    /* if (R_i > R*) then R* = R_i */
    /* comisd compares and sets flags. We want to update if R_i > R* */
    ucomisd %xmm2, %xmm11      /* Compare R_i (xmm11) with R* (xmm2) */
    jbe .skip_update            /* Jump if R_i <= R* (i.e., NOT >), so skip update */
    movsd %xmm11, %xmm2        /* R* = R_i */
    
.skip_update:
    inc %r8
    jmp .loop
    
.loop_end:
    /* If R* == 0, return DBL_MAX */
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm2       /* Compare R* with 0.0 */
    jne .return_cfl_over_r      /* If R* != 0, return cfl/R* */
    
.return_max:
    /* Return DBL_MAX = 0x7fefffffffffffff */
    movsd .LC2(%rip), %xmm0
    leave
    ret
    
.return_cfl_over_r:
    /* Return cfl / R* */
    movsd -16(%rbp), %xmm0
    divsd %xmm2, %xmm0
    leave
    ret

.section .rodata
.LC0:
    .double 1.0
.LC1:
    /* Sign mask: 0x7fffffffffffffff (all bits except sign bit) */
    .quad 0x7fffffffffffffff
.LC2:
    /* DBL_MAX = 1.7976931348623157e+308 */
    .quad 0x7fefffffffffffff
