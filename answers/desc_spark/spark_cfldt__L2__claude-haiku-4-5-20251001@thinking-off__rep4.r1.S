.section .rodata
.align 8
dbl_max: .quad 0x7fefffffffffffff  /* DBL_MAX */
sign_mask: .quad 0x7fffffffffffffff  /* Mask to clear sign bit */

.section .text
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    /* Arguments:
       rdi = n (number of cells)
       rsi = q (pointer to primitive state array)
       xmm0 = dx (positive)
       xmm1 = cfl (positive)
    */
    
    pushq %rbp
    movq %rsp, %rbp
    
    /* xmm0 = dx, xmm1 = cfl */
    /* Compute lambda = 1/dx */
    movabsq $0x3ff0000000000000, %rax  /* 1.0 as double */
    movq %rax, %xmm2
    divsd %xmm0, %xmm2            /* xmm2 = lambda = 1/dx */
    
    /* Initialize R* = 0 */
    xorpd %xmm3, %xmm3            /* xmm3 = R* = 0.0 */
    
    /* Loop through cells */
    xorq %rcx, %rcx                /* rcx = i = 0 */
    
.loop_cells:
    cmpq %rdi, %rcx
    jge .loop_end
    
    /* Compute index: 7*i */
    movq %rcx, %rax
    imulq $7, %rax
    
    /* Load rho = q[7*i + 0] */
    movsd (%rsi,%rax,8), %xmm4
    
    /* Load u = q[7*i + 1] */
    movsd 8(%rsi,%rax,8), %xmm5
    
    /* Load p = q[7*i + 4] */
    movsd 32(%rsi,%rax,8), %xmm6
    
    /* Load gamma = q[7*i + 5] */
    movsd 40(%rsi,%rax,8), %xmm7
    
    /* Compute a^2 = gamma * p / rho */
    movsd %xmm7, %xmm8            /* xmm8 = gamma */
    mulsd %xmm6, %xmm8            /* xmm8 = gamma * p */
    divsd %xmm4, %xmm8            /* xmm8 = a^2 */
    
    /* Compute a = sqrt(a^2) */
    sqrtsd %xmm8, %xmm8           /* xmm8 = a */
    
    /* Compute |u| by masking sign bit */
    leaq sign_mask(%rip), %rax
    movsd (%rax), %xmm9
    andpd %xmm9, %xmm5            /* xmm5 = |u| */
    
    /* s = |u| + a */
    addsd %xmm8, %xmm5            /* xmm5 = s */
    
    /* R_i = s * lambda */
    movsd %xmm5, %xmm10
    mulsd %xmm2, %xmm10           /* xmm10 = R_i */
    
    /* if cfl * R_i > cfl * R* then R* = R_i */
    movsd %xmm10, %xmm11
    mulsd %xmm1, %xmm11           /* xmm11 = cfl * R_i */
    
    movsd %xmm3, %xmm12
    mulsd %xmm1, %xmm12           /* xmm12 = cfl * R* */
    
    comisd %xmm12, %xmm11
    jbe .no_update
    
    movsd %xmm10, %xmm3           /* R* = R_i */
    
.no_update:
    incq %rcx
    jmp .loop_cells
    
.loop_end:
    /* Check if R* == 0 */
    xorpd %xmm4, %xmm4            /* xmm4 = 0.0 */
    comisd %xmm4, %xmm3
    je .return_dbl_max
    
    /* Return cfl / R* */
    movsd %xmm1, %xmm0            /* xmm0 = cfl */
    divsd %xmm3, %xmm0            /* xmm0 = cfl / R* */
    jmp .return
    
.return_dbl_max:
    /* Return DBL_MAX */
    leaq dbl_max(%rip), %rax
    movsd (%rax), %xmm0
    
.return:
    popq %rbp
    ret
