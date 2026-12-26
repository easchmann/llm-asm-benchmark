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
    test rdi, rdi
    jle .return_dbl_max
    
    /* Initialize max_rate to 0.0 */
    xorpd xmm2, xmm2        /* xmm2 = max_rate = 0.0 */
    
    /* Precompute 1/dx for division */
    movsd xmm3, xmm0        /* xmm3 = dx */
    movsd xmm4, xmm0        /* xmm4 = dx */
    
    /* Set up reciprocal for later: we'll divide by dx each iteration */
    mov rcx, 0              /* rcx = loop counter, i = 0 */
    
.loop:
    cmp rcx, rdi            /* if i >= n, exit loop */
    jge .compute_result
    
    /* Load cell i data: q[7*i + ...] */
    mov rax, rcx
    imul rax, 7             /* rax = 7*i (offset in doubles) */
    shl rax, 3              /* rax = 7*i*8 (byte offset) */
    
    /* Load density (q[7*i + 0]) */
    movsd xmm5, [rsi + rax]
    
    /* Load x-velocity (q[7*i + 1]) */
    movsd xmm6, [rsi + rax + 8]
    
    /* Load pressure (q[7*i + 4]) */
    movsd xmm7, [rsi + rax + 32]
    
    /* Load gamma (q[7*i + 5]) */
    movsd xmm8, [rsi + rax + 40]
    
    /* Compute sound speed: sqrt(gamma * pressure / density) */
    /* First: gamma * pressure */
    mulsd xmm8, xmm7        /* xmm8 = gamma * pressure */
    
    /* Divide by density */
    divsd xmm8, xmm5        /* xmm8 = gamma * pressure / density */
    
    /* Take square root */
    sqrtsd xmm8, xmm8       /* xmm8 = sqrt(gamma * pressure / density) */
    
    /* Compute absolute x-velocity */
    movsd xmm9, xmm6
    andpd xmm9, [rip + abs_mask]  /* xmm9 = |x-velocity| */
    
    /* Add: |x-velocity| + sound_speed */
    addsd xmm9, xmm8        /* xmm9 = |vx| + cs */
    
    /* Divide by dx: rate = (|vx| + cs) / dx */
    divsd xmm9, xmm3        /* xmm9 = rate */
    
    /* Update max_rate if this rate is larger */
    maxsd xmm2, xmm9        /* xmm2 = max(max_rate, rate) */
    
    /* Next cell */
    inc rcx
    jmp .loop
    
.compute_result:
    /* Check if max_rate is zero */
    xorpd xmm5, xmm5
    ucomisd xmm2, xmm5
    je .return_dbl_max
    
    /* Result = cfl / max_rate */
    movsd xmm0, xmm1        /* xmm0 = cfl */
    divsd xmm0, xmm2        /* xmm0 = cfl / max_rate */
    ret
    
.return_dbl_max:
    /* Load DBL_MAX: 0x7fefffffffffffff */
    mov rax, 0x7fefffffffffffff
    movq xmm0, rax
    ret

.data
.align 16
abs_mask:
    .quad 0x7fffffffffffffff  /* mask to clear sign bit */
    .quad 0x7fffffffffffffff
