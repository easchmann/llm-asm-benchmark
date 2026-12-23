.globl nrm2
.text

/*
 * double nrm2(long n, const double *x)
 * rdi = n (number of elements)
 * rsi = x (pointer to array of doubles)
 * 
 * Computes the Euclidean norm: sqrt(sum of x[i]^2)
 */
nrm2:
    /* Handle edge case where n <= 0 */
    cmp $0, %rdi
    jle .L_zero
    
    /* Initialize sum to 0.0 */
    xorpd %xmm0, %xmm0    /* xmm0 = 0.0 (for sum of squares) */
    xorpd %xmm1, %xmm1    /* xmm1 = 0.0 (for sum of squares, second accumulator) */
    xorpd %xmm2, %xmm2    /* xmm2 = 0.0 (for sum of squares, third accumulator) */
    xorpd %xmm3, %xmm3    /* xmm3 = 0.0 (for sum of squares, fourth accumulator) */
    
    mov %rdi, %rcx        /* rcx = n */
    mov %rsi, %rax        /* rax = x */
    
    /* Process 4 elements at a time using 4 accumulators */
.L_loop4:
    cmp $3, %rcx
    jle .L_loop1
    
    /* Load 4 doubles and square them */
    movsd (%rax), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm0
    
    movsd 8(%rax), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm1
    
    movsd 16(%rax), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    
    movsd 24(%rax), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    
    add $32, %rax
    sub $4, %rcx
    jmp .L_loop4
    
.L_loop1:
    /* Process remaining elements one at a time */
    cmp $0, %rcx
    jle .L_sum_accumulators
    
    movsd (%rax), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm0
    
    add $8, %rax
    dec %rcx
    jmp .L_loop1
    
.L_sum_accumulators:
    /* Add all accumulators together */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    
    /* Take square root */
    sqrtsd %xmm0, %xmm0
    
    ret
    
.L_zero:
    /* Return 0.0 for n <= 0 */
    xorpd %xmm0, %xmm0
    ret
