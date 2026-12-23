/* nrm2 - compute the Euclidean norm (L2 norm) of a double vector */
/* double nrm2(long n, const double *x) */
/* rdi = n, rsi = x (pointer to doubles) */

.text
.globl nrm2

nrm2:
    /* Input: rdi = n (number of elements), rsi = x (pointer to double array) */
    /* Output: xmm0 = result (double) */
    
    /* Check if n <= 0 */
    cmp $0, %rdi
    jle .L_zero_return
    
    /* Initialize accumulator for sum of squares */
    xorpd %xmm0, %xmm0           /* xmm0 = 0.0 (accumulator) */
    
    /* Check if we have at least 4 elements for AVX2 */
    cmp $4, %rdi
    jl .L_scalar_loop_start
    
    /* Initialize AVX2 accumulator */
    vxorpd %ymm0, %ymm0, %ymm0   /* ymm0 = [0, 0, 0, 0] */
    
    /* Calculate number of 4-element chunks */
    mov %rdi, %rax
    shr $2, %rax                 /* rax = n / 4 */
    xor %rcx, %rcx               /* rcx = loop counter */
    
.L_avx2_loop:
    cmp %rax, %rcx
    jge .L_avx2_done
    
    /* Calculate address: x + 4*rcx*8 = x + rcx*32 */
    mov %rcx, %r8
    shl $5, %r8                  /* r8 = rcx * 32 (4 doubles * 8 bytes) */
    add %rsi, %r8                /* r8 = address of x[4*rcx] */
    
    /* Load 4 doubles */
    vmovupd (%r8), %ymm1         /* ymm1 = [x[i], x[i+1], x[i+2], x[i+3]] */
    
    /* Square and add to accumulator */
    vmulpd %ymm1, %ymm1, %ymm1   /* ymm1 = [x[i]^2, ...] */
    vaddpd %ymm1, %ymm0, %ymm0   /* ymm0 += ymm1 */
    
    inc %rcx
    jmp .L_avx2_loop
    
.L_avx2_done:
    /* Reduce ymm0 to xmm0 by summing all 4 doubles */
    /* Extract upper 128 bits */
    vextractf128 $1, %ymm0, %xmm1
    /* Add upper and lower */
    addpd %xmm1, %xmm0           /* xmm0 = [low0+high0, low1+high1] */
    /* Now sum the two elements in xmm0 */
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1        /* xmm1 = [xmm0[1], xmm0[1]] */
    addsd %xmm1, %xmm0           /* xmm0 = xmm0[0] + xmm0[1] */
    
    /* Calculate starting index for remaining elements */
    mov %rax, %rcx
    shl $2, %rcx                 /* rcx = (n/4)*4, the first unprocessed index */
    
    cmp %rcx, %rdi
    je .L_sqrt_result
    jmp .L_scalar_loop
    
.L_scalar_loop_start:
    xor %rcx, %rcx               /* rcx = 0 if we're starting scalar processing from start */
    
.L_scalar_loop:
    cmp %rcx, %rdi
    jge .L_sqrt_result
    
    /* Load one double: x[rcx] */
    movsd (%rsi, %rcx, 8), %xmm1
    /* Square it */
    mulsd %xmm1, %xmm1
    /* Add to accumulator */
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_scalar_loop
    
.L_sqrt_result:
    /* Take square root */
    sqrtsd %xmm0, %xmm0
    ret
    
.L_zero_return:
    /* Return 0.0 */
    xorpd %xmm0, %xmm0
    ret
