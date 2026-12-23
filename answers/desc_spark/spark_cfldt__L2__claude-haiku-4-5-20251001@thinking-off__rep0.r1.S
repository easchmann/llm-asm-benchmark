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
    push %rbx
    
    /* Save dx and cfl on stack */
    sub $16, %rsp
    movsd %xmm0, (%rsp)        /* [rsp] = dx */
    movsd %xmm1, 8(%rsp)       /* [rsp+8] = cfl */
    
    /* Initialize R* = 0 */
    xorpd %xmm2, %xmm2         /* xmm2 = R_star = 0.0 */
    
    /* lambda = 1/dx */
    movsd .LC0(%rip), %xmm3    /* xmm3 = 1.0 */
    divsd (%rsp), %xmm3        /* xmm3 = lambda = 1.0 / dx */
    
    /* Loop counter */
    xor %r8, %r8               /* i = 0 */
    
.loop:
    cmp %r8, %rdi
    jge .loop_end
    
    /* Calculate offset for cell i: 7*i */
    mov %r8, %r9
    imul $7, %r9
    
    /* Load density at q[7*i] */
    movsd (%rsi,%r9,8), %xmm4  /* xmm4 = rho_i */
    
    /* Load x-velocity at q[7*i+1] */
    movsd 8(%rsi,%r9,8), %xmm5 /* xmm5 = u_i */
    
    /* Load pressure at q[7*i+4] */
    movsd 32(%rsi,%r9,8), %xmm6 /* xmm6 = p_i */
    
    /* Load gamma at q[7*i+5] */
    movsd 40(%rsi,%r9,8), %xmm7 /* xmm7 = gamma_i */
    
    /* Calculate a_i^2 = gamma_i * p_i / rho_i */
    movsd %xmm7, %xmm8
    mulsd %xmm6, %xmm8         /* xmm8 = gamma_i * p_i */
    divsd %xmm4, %xmm8         /* xmm8 = a_i^2 */
    
    /* Calculate sqrt(a_i^2) = a_i */
    sqrtsd %xmm8, %xmm8        /* xmm8 = a_i */
    
    /* Calculate |u_i| */
    movsd %xmm5, %xmm9
    movsd .LC0(%rip), %xmm14   /* Load 1.0 for comparison */
    xorpd %xmm10, %xmm10       /* xmm10 = 0.0 */
    comisd %xmm10, %xmm9
    jae .abs_done
    xorpd %xmm10, %xmm10
    subsd %xmm9, %xmm10
    movsd %xmm10, %xmm9
.abs_done:
    /* xmm9 = |u_i| */
    
    /* Calculate s_i = |u_i| + a_i */
    addsd %xmm8, %xmm9         /* xmm9 = s_i */
    
    /* Calculate R_i = s_i * lambda */
    movsd %xmm9, %xmm10
    mulsd %xmm3, %xmm10        /* xmm10 = R_i */
    
    /* Calculate cfl * R_i */
    movsd 8(%rsp), %xmm11
    movsd %xmm10, %xmm12
    mulsd %xmm11, %xmm12       /* xmm12 = cfl * R_i */
    
    /* Calculate cfl * R* */
    movsd %xmm2, %xmm13
    mulsd %xmm11, %xmm13       /* xmm13 = cfl * R* */
    
    /* if (cfl * R_i > cfl * R*) then R* = R_i */
    comisd %xmm13, %xmm12
    jbe .skip_update
    movsd %xmm10, %xmm2        /* R* = R_i */
    
.skip_update:
    inc %r8
    jmp .loop
    
.loop_end:
    /* If R* == 0, return DBL_MAX */
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm2
    je .return_max
    
    /* Return cfl / R* */
    movsd 8(%rsp), %xmm0
    divsd %xmm2, %xmm0
    
    add $16, %rsp
    pop %rbx
    ret
    
.return_max:
    /* Return DBL_MAX = 0x7fefffffffffffff */
    mov $0x7fefffffffffffff, %rax
    movq %rax, %xmm0
    add $16, %rsp
    pop %rbx
    ret

.section .rodata
.LC0:
    .double 1.0
