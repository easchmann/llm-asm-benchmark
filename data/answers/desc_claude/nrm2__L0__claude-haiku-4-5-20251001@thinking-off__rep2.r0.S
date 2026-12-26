/* nrm2 - Compute the L2 norm of a vector */
/* double nrm2(long n, const double *x) */
/* rdi = n, rsi = x pointer */

.globl nrm2
.type nrm2, @function
nrm2:
    /* Handle small n with scalar code, use AVX2 for larger n */
    cmp $1, %rdi
    jl .Lreturn_zero
    
    /* Use AVX2 if n >= 4, otherwise scalar */
    cmp $4, %rdi
    jl .Lscalar_loop
    
    /* AVX2 path for n >= 4 */
    vxorpd %ymm0, %ymm0, %ymm0    /* ymm0 = 0.0 (accumulator for sum) */
    xor %rax, %rax                 /* rax = loop counter */
    
    /* Process 4 doubles at a time (32 bytes) */
    mov %rdi, %rcx
    shr $2, %rcx                   /* rcx = n / 4 */
    
.Lavx2_loop:
    cmp $0, %rcx
    je .Lprocess_remainder
    
    /* Load 4 doubles: x[i], x[i+1], x[i+2], x[i+3] */
    vmovupd (%rsi, %rax, 8), %ymm1
    
    /* Multiply by itself: x[i]*x[i], etc. */
    vmulpd %ymm1, %ymm1, %ymm1
    
    /* Add to accumulator */
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $32, %rax                  /* rax += 4 elements (4*8 bytes) */
    dec %rcx
    jnz .Lavx2_loop
    
.Lprocess_remainder:
    /* Process remaining elements (0-3) */
    mov %rdi, %rcx
    and $3, %rcx                   /* rcx = n % 4 */
    
    /* Extract sum from ymm0: horizontal add */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
    /* Convert to scalar in xmm0 */
    cmp $0, %rcx
    je .Lcompute_sqrt
    
    /* Process remaining 1-3 elements */
    mov %rax, %rdx
    shr $3, %rdx                   /* rdx = number of elements already processed */
    
.Lremainder_loop:
    cmp $0, %rcx
    je .Lcompute_sqrt
    
    /* Load one double */
    movsd (%rsi, %rdx, 8), %xmm1
    
    /* Multiply by itself */
    mulsd %xmm1, %xmm1
    
    /* Add to accumulator */
    addsd %xmm1, %xmm0
    
    inc %rdx
    dec %rcx
    jmp .Lremainder_loop
    
.Lcompute_sqrt:
    /* Take square root */
    sqrtsd %xmm0, %xmm0
    vzeroupper                     /* Clear upper half of ymm registers */
    ret
    
.Lscalar_loop:
    /* Scalar implementation for small n */
    xorpd %xmm0, %xmm0            /* xmm0 = 0.0 */
    xor %rax, %rax                 /* rax = loop counter */
    
.Lscalar_loop_body:
    cmp %rax, %rdi
    jle .Lcompute_sqrt
    
    /* Load x[i] */
    movsd (%rsi, %rax, 8), %xmm1
    
    /* Multiply by itself */
    mulsd %xmm1, %xmm1
    
    /* Add to accumulator */
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .Lscalar_loop_body
    
.Lreturn_zero:
    /* Return 0.0 if n < 1 */
    xorpd %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
