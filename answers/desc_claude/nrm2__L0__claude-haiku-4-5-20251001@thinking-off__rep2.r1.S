/* nrm2 - Compute the L2 norm of a vector */
/* double nrm2(long n, const double *x) */
/* rdi = n, rsi = x pointer */

.globl nrm2
.type nrm2, @function
nrm2:
    /* Handle edge case where n < 1 */
    cmp $1, %rdi
    jl .Lreturn_zero
    
    /* Use AVX2 if n >= 4, otherwise scalar */
    cmp $4, %rdi
    jl .Lscalar_loop
    
    /* AVX2 path for n >= 4 */
    vxorpd %ymm0, %ymm0, %ymm0    /* ymm0 = 0.0 (accumulator for sum of squares) */
    xor %rax, %rax                 /* rax = loop counter (in elements) */
    
    /* Process 4 doubles at a time (32 bytes) */
    mov %rdi, %rcx
    shr $2, %rcx                   /* rcx = n / 4 (number of 4-element chunks) */
    
.Lavx2_loop:
    cmp $0, %rcx
    je .Lprocess_remainder
    
    /* Load 4 doubles: x[i], x[i+1], x[i+2], x[i+3] */
    vmovupd (%rsi, %rax, 8), %ymm1
    
    /* Multiply by itself: x[i]*x[i], etc. */
    vmulpd %ymm1, %ymm1, %ymm1
    
    /* Add to accumulator */
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %rax                   /* rax += 4 elements */
    dec %rcx
    jnz .Lavx2_loop
    
.Lprocess_remainder:
    /* Horizontal sum of ymm0: sum all 4 doubles */
    /* ymm0 = [d0, d1, d2, d3] */
    vextractf128 $1, %ymm0, %xmm1  /* xmm1 = [d2, d3] */
    vaddpd %xmm0, %xmm1, %xmm0     /* xmm0 = [d0+d2, d1+d3] */
    vhaddpd %xmm0, %xmm0, %xmm0    /* xmm0 = [d0+d2+d1+d3, ...] */
    
    /* Process remaining elements (0-3) */
    mov %rdi, %rcx
    and $3, %rcx                   /* rcx = n % 4 */
    
    cmp $0, %rcx
    je .Lcompute_sqrt
    
    /* Process remaining 1-3 elements */
.Lremainder_loop:
    cmp $0, %rcx
    je .Lcompute_sqrt
    
    /* Load one double */
    movsd (%rsi, %rax, 8), %xmm1
    
    /* Multiply by itself */
    mulsd %xmm1, %xmm1
    
    /* Add to accumulator */
    addsd %xmm1, %xmm0
    
    add $1, %rax
    dec %rcx
    jmp .Lremainder_loop
    
.Lcompute_sqrt:
    /* Take square root of the sum */
    sqrtsd %xmm0, %xmm0
    vzeroupper                     /* Clear upper half of ymm registers */
    ret
    
.Lscalar_loop:
    /* Scalar implementation for small n */
    xorpd %xmm0, %xmm0            /* xmm0 = 0.0 */
    xor %rax, %rax                 /* rax = loop counter */
    
.Lscalar_loop_body:
    cmp %rax, %rdi
    jle .Lscalar_return
    
    /* Load x[i] */
    movsd (%rsi, %rax, 8), %xmm1
    
    /* Multiply by itself */
    mulsd %xmm1, %xmm1
    
    /* Add to accumulator */
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .Lscalar_loop_body
    
.Lscalar_return:
    /* Take square root */
    sqrtsd %xmm0, %xmm0
    ret
    
.Lreturn_zero:
    /* Return 0.0 if n < 1 */
    xorpd %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
