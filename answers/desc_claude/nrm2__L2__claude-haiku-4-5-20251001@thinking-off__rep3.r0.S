.globl nrm2
.type nrm2, @function

/* 
 * double nrm2(long n, const double *x)
 * 
 * rdi = n (number of elements)
 * rsi = x (pointer to array of doubles)
 * 
 * Returns: xmm0 = sqrt(sum of x[i]^2)
 */

nrm2:
    .cfi_startproc
    
    /* Handle edge case: n <= 0 (return 0.0) */
    cmp $0, %rdi
    jle .L_return_zero
    
    /* Initialize sum to 0 */
    xorpd %xmm1, %xmm1      /* xmm1 = 0.0 (will accumulate sum) */
    xorpd %xmm2, %xmm2      /* xmm2 = 0.0 (second accumulator for unroll) */
    
    /* Process 4 doubles at a time using AVX2 */
    mov %rdi, %rcx
    shr $2, %rcx            /* rcx = n / 4 */
    jz .L_process_remaining
    
    vxorpd %ymm3, %ymm3, %ymm3  /* ymm3 = 0 (accumulator for 4 doubles) */
    
.L_loop_4:
    vmovupd (%rsi), %ymm0   /* Load 4 doubles: x[0], x[1], x[2], x[3] */
    vmulpd %ymm0, %ymm0, %ymm0  /* Square each element */
    vaddpd %ymm0, %ymm3, %ymm3  /* Add to accumulator */
    
    add $32, %rsi           /* Move to next 4 doubles */
    dec %rcx
    jnz .L_loop_4
    
    /* Reduce ymm3 to scalar */
    vextractf128 $1, %ymm3, %xmm0  /* Extract high 128 bits */
    vaddpd %xmm0, %xmm3, %xmm3     /* Add to low 128 bits */
    movhlps %xmm3, %xmm0           /* Move high double to low */
    addsd %xmm0, %xmm3             /* Add to get final sum */
    movsd %xmm3, %xmm1             /* Store result in xmm1 */
    
.L_process_remaining:
    /* Process remaining doubles (0-3) */
    mov %rdi, %rcx
    and $3, %rcx            /* rcx = n % 4 */
    jz .L_compute_sqrt
    
.L_loop_1:
    movsd (%rsi), %xmm0     /* Load one double */
    mulsd %xmm0, %xmm0      /* Square it */
    addsd %xmm0, %xmm1      /* Add to sum */
    
    add $8, %rsi
    dec %rcx
    jnz .L_loop_1
    
.L_compute_sqrt:
    /* xmm1 contains the sum of squares */
    sqrtsd %xmm1, %xmm0     /* xmm0 = sqrt(sum) */
    ret
    
.L_return_zero:
    xorpd %xmm0, %xmm0      /* Return 0.0 */
    ret
    
    .cfi_endproc
.size nrm2, .-nrm2
