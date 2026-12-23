.globl dot
.section .text

/* 
 * dot(long n, const double *x, const double *y)
 * 
 * Arguments (System V x86-64 calling convention):
 *   rdi = n (number of elements)
 *   rsi = x (pointer to double array)
 *   rdx = y (pointer to double array)
 * 
 * Return value:
 *   xmm0 = dot product (double)
 */
dot:
    /* Handle n <= 0 (though spec says n >= 1) */
    cmp $0, %rdi
    jle .L_zero
    
    /* Use AVX2 for vectorized computation when possible */
    xorpd %xmm0, %xmm0      /* xmm0 = 0.0 (accumulator for result) */
    xorpd %xmm1, %xmm1      /* xmm1 = 0.0 (extra accumulator) */
    xorpd %xmm2, %xmm2      /* xmm2 = 0.0 (extra accumulator) */
    xorpd %xmm3, %xmm3      /* xmm3 = 0.0 (extra accumulator) */
    
    mov %rdi, %rax          /* rax = n (counter) */
    xor %rcx, %rcx          /* rcx = 0 (index) */
    
    /* Process 4 elements at a time using 4 accumulators for better ILP */
.L_loop_4:
    cmp $4, %rax
    jl .L_loop_1            /* if remaining < 4, go to scalar loop */
    
    /* Load x[rcx], x[rcx+1], x[rcx+2], x[rcx+3] */
    movsd 0(%rsi, %rcx, 8), %xmm4
    movsd 8(%rsi, %rcx, 8), %xmm5
    movsd 16(%rsi, %rcx, 8), %xmm6
    movsd 24(%rsi, %rcx, 8), %xmm7
    
    /* Load y[rcx], y[rcx+1], y[rcx+2], y[rcx+3] */
    mulsd 0(%rdx, %rcx, 8), %xmm4
    mulsd 8(%rdx, %rcx, 8), %xmm5
    mulsd 16(%rdx, %rcx, 8), %xmm6
    mulsd 24(%rdx, %rcx, 8), %xmm7
    
    /* Add to accumulators */
    addsd %xmm4, %xmm0
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm2
    addsd %xmm7, %xmm3
    
    /* Update index and counter */
    add $4, %rcx
    sub $4, %rax
    jmp .L_loop_4
    
    /* Process remaining elements one by one */
.L_loop_1:
    test %rax, %rax
    jz .L_done
    
    movsd 0(%rsi, %rcx, 8), %xmm4
    mulsd 0(%rdx, %rcx, 8), %xmm4
    addsd %xmm4, %xmm0
    
    add $1, %rcx
    sub $1, %rax
    jmp .L_loop_1
    
.L_done:
    /* Sum up all accumulators */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    ret
    
.L_zero:
    xorpd %xmm0, %xmm0      /* return 0.0 */
    ret
