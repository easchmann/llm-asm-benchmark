/* spark_cfldt - CFL timestep computation for x86-64
   double spark_cfldt(long n, const double *q, double dx, double cfl)
   
   rdi = n (number of cells)
   rsi = q (pointer to primitive state array)
   xmm0 = dx (positive)
   xmm1 = cfl (positive)
*/

.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    /* Save registers we'll use */
    push %rbx
    push %r12
    
    /* Setup */
    movsd %xmm0, %xmm2      /* xmm2 = dx */
    movsd %xmm1, %xmm3      /* xmm3 = cfl */
    
    /* Compute lambda = 1/dx */
    /* Load 1.0 as a double: 0x3FF0000000000000 */
    mov $0x3FF0000000000000, %rax
    movq %rax, %xmm4
    divsd %xmm2, %xmm4      /* xmm4 = lambda = 1/dx */
    
    /* Multiply cfl * lambda */
    movsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5      /* xmm5 = cfl * lambda */
    
    /* Initialize R* = 0 */
    xorpd %xmm6, %xmm6      /* xmm6 = R* = 0.0 */
    
    /* Check if n <= 0 (shouldn't happen per spec, but be safe) */
    test %rdi, %rdi
    jle .return_max
    
    /* Loop through cells */
    xor %rcx, %rcx          /* rcx = cell counter (i) */
    
.loop_cells:
    cmp %rcx, %rdi
    jle .loop_done
    
    /* Calculate q index: 7*i */
    mov %rcx, %rax
    imul $7, %rax           /* rax = 7*i */
    
    /* Load rho, u, p, gamma from q array */
    movsd (%rsi, %rax, 8), %xmm7      /* xmm7 = rho (q[7*i+0]) */
    movsd 8(%rsi, %rax, 8), %xmm8     /* xmm8 = u (q[7*i+1]) */
    movsd 32(%rsi, %rax, 8), %xmm9    /* xmm9 = p (q[7*i+4]) */
    movsd 40(%rsi, %rax, 8), %xmm10   /* xmm10 = gamma (q[7*i+5]) */
    
    /* Compute a_i^2 = gamma * p / rho */
    movsd %xmm10, %xmm11
    mulsd %xmm9, %xmm11     /* xmm11 = gamma * p */
    divsd %xmm7, %xmm11     /* xmm11 = a_i^2 = gamma * p / rho */
    
    /* Compute a_i = sqrt(a_i^2) */
    sqrtsd %xmm11, %xmm11   /* xmm11 = a_i */
    
    /* Compute s_i = |u| + a */
    movsd %xmm8, %xmm12
    /* Get absolute value of u */
    mov $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm13
    andpd %xmm13, %xmm12    /* xmm12 = |u| */
    addsd %xmm11, %xmm12    /* xmm12 = s_i = |u| + a */
    
    /* Compute R_i = s_i * lambda */
    movsd %xmm12, %xmm13
    mulsd %xmm4, %xmm13     /* xmm13 = R_i = s_i * lambda */
    
    /* Compute cfl * R_i */
    movsd %xmm13, %xmm14
    mulsd %xmm5, %xmm14     /* xmm14 = cfl * R_i = cfl * s_i * lambda */
    
    /* Compare: if cfl * R_i > cfl * R* then R* = R_i */
    movsd %xmm6, %xmm15
    mulsd %xmm5, %xmm15     /* xmm15 = cfl * R* */
    
    ucomisd %xmm15, %xmm14
    jbe .skip_update
    movsd %xmm13, %xmm6     /* R* = R_i */
    
.skip_update:
    inc %rcx
    jmp .loop_cells
    
.loop_done:
    /* Check if R* == 0 */
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm6
    je .return_max
    
    /* Compute result = cfl / R* */
    movsd %xmm3, %xmm0      /* xmm0 = cfl */
    divsd %xmm6, %xmm0      /* xmm0 = cfl / R* */
    jmp .done
    
.return_max:
    /* Return DBL_MAX */
    mov $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    
.done:
    pop %r12
    pop %rbx
    ret
