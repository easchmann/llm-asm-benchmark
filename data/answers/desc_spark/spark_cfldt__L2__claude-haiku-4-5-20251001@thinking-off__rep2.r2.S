.section .rodata
.align 8
.LC0: .quad 0x3ff0000000000000    /* 1.0 */
.LC1: .quad 0x7fffffffffffffff    /* sign mask */
.LC2: .quad 0x7fefffffffffffff    /* DBL_MAX */

.text
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    /* Arguments:
       rdi = n (number of cells)
       rsi = q (pointer to primitive state array)
       xmm0 = dx (double)
       xmm1 = cfl (double)
    */
    
    pushq %rbp
    movq %rsp, %rbp
    subq $16, %rsp
    
    /* Save cfl and dx on stack */
    movsd %xmm1, -8(%rbp)      /* cfl at -8(%rbp) */
    
    /* Compute lambda = 1/dx */
    movsd .LC0(%rip), %xmm2    /* xmm2 = 1.0 */
    divsd %xmm0, %xmm2         /* xmm2 = lambda = 1/dx */
    
    /* Initialize R* = 0 */
    xorpd %xmm3, %xmm3         /* xmm3 = R* = 0 */
    
    /* Loop counter */
    xorq %rax, %rax            /* rax = i */
    
    /* Load sign mask for absolute value */
    movsd .LC1(%rip), %xmm15   /* xmm15 = sign mask */
    
.loop:
    cmpq %rdi, %rax
    jge .loop_end
    
    /* Compute offset: 7*i in terms of doubles */
    movq %rax, %rcx
    imulq $7, %rcx             /* rcx = 7*i */
    
    /* Load q[7*i+0] = rho into xmm4 */
    movsd (%rsi, %rcx, 8), %xmm4
    
    /* Load q[7*i+1] = u_x into xmm5 */
    movsd 8(%rsi, %rcx, 8), %xmm5
    
    /* Load q[7*i+4] = p into xmm6 */
    movsd 32(%rsi, %rcx, 8), %xmm6
    
    /* Load q[7*i+5] = gamma into xmm7 */
    movsd 40(%rsi, %rcx, 8), %xmm7
    
    /* Compute a^2 = gamma * p / rho */
    movsd %xmm6, %xmm8
    mulsd %xmm7, %xmm8         /* xmm8 = gamma * p */
    divsd %xmm4, %xmm8         /* xmm8 = a^2 */
    
    /* Compute a = sqrt(a^2) */
    sqrtsd %xmm8, %xmm8
    
    /* Compute |u_x| */
    movsd %xmm5, %xmm9
    andpd %xmm15, %xmm9        /* xmm9 = |u_x| */
    
    /* Compute s = |u_x| + a */
    addsd %xmm8, %xmm9         /* xmm9 = s */
    
    /* Compute R_i = s * lambda */
    mulsd %xmm2, %xmm9         /* xmm9 = R_i */
    
    /* Compare: if R_i > R* then update R* */
    ucomisd %xmm3, %xmm9
    jbe .no_update
    
    /* Update R* = R_i */
    movsd %xmm9, %xmm3
    
.no_update:
    incq %rax
    jmp .loop
    
.loop_end:
    /* Check if R* == 0 */
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    je .return_max
    
    /* Return cfl / R* */
    movsd -8(%rbp), %xmm0      /* xmm0 = cfl */
    divsd %xmm3, %xmm0         /* xmm0 = cfl / R* */
    
    movq %rbp, %rsp
    popq %rbp
    ret
    
.return_max:
    movsd .LC2(%rip), %xmm0    /* xmm0 = DBL_MAX */
    movq %rbp, %rsp
    popq %rbp
    ret
