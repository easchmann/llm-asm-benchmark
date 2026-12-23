/* spark_cfldt - compute stable timestep for CFL condition
 * rdi = n (number of cells)
 * rsi = q (pointer to primitive state array)
 * xmm0 = dx (positive)
 * xmm1 = cfl (positive)
 * Returns: xmm0 = stable timestep
 */

.globl spark_cfldt
spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    
    /* Handle edge case: n < 1 is not supposed to happen, but we proceed */
    testq %rdi, %rdi
    jle .return_dbl_max
    
    /* Initialize max_rate to 0.0 */
    xorpd %xmm2, %xmm2        /* xmm2 = max_rate = 0.0 */
    
    /* Precompute 1/dx for division */
    movsd %xmm0, %xmm3        /* xmm3 = dx */
    
    /* Set up loop counter */
    xorq %rcx, %rcx           /* rcx = loop counter, i = 0 */
    
.loop:
    cmpq %rdi, %rcx            /* if i >= n, exit loop */
    jge .compute_result
    
    /* Load cell i data: q[7*i + ...] */
    movq %rcx, %rax
    imulq $7, %rax             /* rax = 7*i (offset in doubles) */
    shlq $3, %rax              /* rax = 7*i*8 (byte offset) */
    
    /* Load density (q[7*i + 0]) */
    movsd (%rsi, %rax), %xmm5
    
    /* Load x-velocity (q[7*i + 1]) */
    movsd 8(%rsi, %rax), %xmm6
    
    /* Load pressure (q[7*i + 4]) */
    movsd 32(%rsi, %rax), %xmm7
    
    /* Load gamma (q[7*i + 5]) */
    movsd 40(%rsi, %rax), %xmm8
    
    /* Compute sound speed: sqrt(gamma * pressure / density) */
    /* First: gamma * pressure */
    mulsd %xmm7, %xmm8        /* xmm8 = gamma * pressure */
    
    /* Divide by density */
    divsd %xmm5, %xmm8        /* xmm8 = gamma * pressure / density */
    
    /* Take square root */
    sqrtsd %xmm8, %xmm8       /* xmm8 = sqrt(gamma * pressure / density) */
    
    /* Compute absolute x-velocity */
    movsd %xmm6, %xmm9
    andpd abs_mask(%rip), %xmm9  /* xmm9 = |x-velocity| */
    
    /* Add: |x-velocity| + sound_speed */
    addsd %xmm8, %xmm9        /* xmm9 = |vx| + cs */
    
    /* Divide by dx: rate = (|vx| + cs) / dx */
    divsd %xmm3, %xmm9        /* xmm9 = rate */
    
    /* Update max_rate if this rate is larger */
    maxsd %xmm9, %xmm2        /* xmm2 = max(max_rate, rate) */
    
    /* Next cell */
    incq %rcx
    jmp .loop
    
.compute_result:
    /* Check if max_rate is zero */
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm2
    je .return_dbl_max
    
    /* Result = cfl / max_rate */
    movsd %xmm1, %xmm0        /* xmm0 = cfl */
    divsd %xmm2, %xmm0        /* xmm0 = cfl / max_rate */
    ret
    
.return_dbl_max:
    /* Load DBL_MAX: 0x7fefffffffffffff */
    movq $0x7fefffffffffffff, %rax
    movq %rax, %xmm0
    ret

.data
.align 16
abs_mask:
    .quad 0x7fffffffffffffff  /* mask to clear sign bit */
    .quad 0x7fffffffffffffff
