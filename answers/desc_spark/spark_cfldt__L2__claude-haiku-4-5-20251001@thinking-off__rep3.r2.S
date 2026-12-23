.file "spark_cfldt.S"
.text
.globl spark_cfldt

/* Function: double spark_cfldt(long n, const double *q, double dx, double cfl)
 * rdi = n
 * rsi = q (pointer to array)
 * xmm0 = dx
 * xmm1 = cfl
 * 
 * Returns: xmm0 = cfl / R* or DBL_MAX
 */
spark_cfldt:
    push %rbx
    
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    
    /* Precompute 1/dx (lambda) */
    /* We need 1.0 / dx. Use movsd to load dx into xmm2, then compute reciprocal */
    movsd %xmm0, %xmm2
    movsd %xmm1, %xmm3      /* Save cfl temporarily */
    
    /* Create 1.0 by doing 1.0/1.0 or use xor and then set bit pattern */
    /* Better: move dx to xmm2, and compute 1.0/dx */
    /* Create 1.0: we can use a register */
    movq $0x3ff0000000000000, %rax  /* 1.0 in double format */
    movq %rax, %xmm4
    divsd %xmm2, %xmm4     /* xmm4 = 1/dx (lambda) */
    
    /* Restore cfl */
    movsd %xmm3, %xmm1
    
    /* Initialize R* = 0 */
    xorpd %xmm5, %xmm5     /* xmm5 = R* = 0 */
    
    /* Loop through cells */
    xor %rcx, %rcx         /* rcx = i = 0 */
    
.loop_cells:
    cmp %rdi, %rcx         /* Compare i with n */
    jge .loop_end          /* if i >= n, exit loop */
    
    /* Calculate array offset: q + 7*i*8 */
    mov %rcx, %rax
    imul $56, %rax         /* 7*8 = 56 */
    
    /* Load density: q[7*i+0] */
    movsd (%rsi, %rax), %xmm6      /* xmm6 = rho */
    
    /* Load x-velocity: q[7*i+1] */
    movsd 8(%rsi, %rax), %xmm7     /* xmm7 = u */
    
    /* Load pressure: q[7*i+4] */
    movsd 32(%rsi, %rax), %xmm8    /* xmm8 = p */
    
    /* Load gamma: q[7*i+5] */
    movsd 40(%rsi, %rax), %xmm9    /* xmm9 = gamma */
    
    /* Compute a_i^2 = gamma_i * p_i / rho_i */
    movsd %xmm9, %xmm10    /* xmm10 = gamma */
    mulsd %xmm8, %xmm10    /* xmm10 = gamma * p */
    divsd %xmm6, %xmm10    /* xmm10 = a_i^2 */
    
    /* Compute sqrt(a_i^2) = a_i */
    sqrtsd %xmm10, %xmm10  /* xmm10 = a_i */
    
    /* Compute |u_i| */
    movsd %xmm7, %xmm11    /* xmm11 = u */
    movq $0x7fffffffffffffff, %rbx
    movq %rbx, %xmm12
    andpd %xmm12, %xmm11   /* xmm11 = |u| */
    
    /* Compute s_i = |u_i| + sqrt(a_i^2) */
    addsd %xmm10, %xmm11   /* xmm11 = s_i */
    
    /* Compute R_i = s_i * lambda */
    movsd %xmm11, %xmm12   /* xmm12 = s_i */
    mulsd %xmm4, %xmm12    /* xmm12 = R_i */
    
    /* Check if cfl * R_i > cfl * R* */
    movsd %xmm12, %xmm13   /* xmm13 = R_i */
    mulsd %xmm1, %xmm13    /* xmm13 = cfl * R_i */
    
    movsd %xmm5, %xmm14    /* xmm14 = R* */
    mulsd %xmm1, %xmm14    /* xmm14 = cfl * R* */
    
    comisd %xmm14, %xmm13  /* Compare cfl*R_i with cfl*R* */
    jbe .skip_update       /* if cfl*R_i <= cfl*R*, skip */
    
    /* Update R* = R_i */
    movsd %xmm12, %xmm5    /* xmm5 = R* = R_i */
    
.skip_update:
    inc %rcx
    jmp .loop_cells
    
.loop_end:
    /* Check if R* == 0 */
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5
    je .return_dbl_max
    
    /* Return cfl / R* */
    movsd %xmm1, %xmm0     /* xmm0 = cfl */
    divsd %xmm5, %xmm0     /* xmm0 = cfl / R* */
    jmp .return
    
.return_dbl_max:
    /* Return DBL_MAX = 1.7976931348623157e+308 */
    movq $0x7fefffffffffffff, %rax
    movq %rax, %xmm0
    
.return:
    pop %rbx
    ret
