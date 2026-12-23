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
    push %r12
    
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    
    /* Precompute 1/dx */
    movsd %xmm0, %xmm2
    movsd .LC_one(%rip), %xmm3
    divsd %xmm2, %xmm3      /* xmm3 = 1/dx (lambda) */
    
    /* Initialize R* = 0 */
    xorpd %xmm4, %xmm4      /* xmm4 = R* = 0 */
    
    /* cfl is already in xmm1 */
    
    /* Loop through cells */
    xor %rcx, %rcx          /* rcx = i = 0 */
    
.loop_cells:
    cmp %rcx, %rdi
    jle .loop_end
    
    /* Calculate array offset: q + 7*i*8 */
    mov %rcx, %rax
    imul $56, %rax          /* 7*8 = 56 */
    
    /* Load density: q[7*i+0] */
    movsd (%rsi, %rax), %xmm5     /* xmm5 = rho */
    
    /* Load x-velocity: q[7*i+1] */
    movsd 8(%rsi, %rax), %xmm6    /* xmm6 = u */
    
    /* Load pressure: q[7*i+4] */
    movsd 32(%rsi, %rax), %xmm7   /* xmm7 = p */
    
    /* Load gamma: q[7*i+5] */
    movsd 40(%rsi, %rax), %xmm8   /* xmm8 = gamma */
    
    /* Compute a_i^2 = gamma_i * p_i / rho_i */
    movsd %xmm8, %xmm9     /* xmm9 = gamma */
    mulsd %xmm7, %xmm9     /* xmm9 = gamma * p */
    divsd %xmm5, %xmm9     /* xmm9 = a_i^2 */
    
    /* Compute sqrt(a_i^2) = a_i */
    sqrtsd %xmm9, %xmm9    /* xmm9 = a_i */
    
    /* Compute |u_i| */
    movsd %xmm6, %xmm10    /* xmm10 = u */
    andpd .LC_abs_mask(%rip), %xmm10  /* xmm10 = |u| */
    
    /* Compute s_i = |u_i| + sqrt(a_i^2) */
    addsd %xmm9, %xmm10    /* xmm10 = s_i */
    
    /* Compute R_i = s_i * lambda */
    movsd %xmm10, %xmm11   /* xmm11 = s_i */
    mulsd %xmm3, %xmm11    /* xmm11 = R_i */
    
    /* Check if cfl * R_i > cfl * R* */
    movsd %xmm11, %xmm12   /* xmm12 = R_i */
    mulsd %xmm1, %xmm12    /* xmm12 = cfl * R_i */
    
    movsd %xmm4, %xmm13    /* xmm13 = R* */
    mulsd %xmm1, %xmm13    /* xmm13 = cfl * R* */
    
    comisd %xmm13, %xmm12  /* Compare cfl*R_i with cfl*R* */
    jbe .skip_update       /* if cfl*R_i <= cfl*R*, skip */
    
    /* Update R* = R_i */
    movsd %xmm11, %xmm4    /* xmm4 = R* = R_i */
    
.skip_update:
    inc %rcx
    jmp .loop_cells
    
.loop_end:
    /* Check if R* == 0 */
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm4
    je .return_dbl_max
    
    /* Return cfl / R* */
    movsd %xmm1, %xmm0     /* xmm0 = cfl */
    divsd %xmm4, %xmm0     /* xmm0 = cfl / R* */
    jmp .return
    
.return_dbl_max:
    /* Return DBL_MAX */
    movsd .LC_dbl_max(%rip), %xmm0
    
.return:
    pop %r12
    pop %rbx
    ret

.section .rodata
.LC_one:
    .double 1.0

.LC_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.LC_dbl_max:
    .double 1.7976931348623157e+308
