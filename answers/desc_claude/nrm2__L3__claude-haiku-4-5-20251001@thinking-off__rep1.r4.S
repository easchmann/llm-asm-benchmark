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
    
    /* Initialize scalar accumulator */
    xorpd %xmm0, %xmm0           /* xmm0 = 0.0 (accumulator) */
    
    /* Check if we have at least 4 elements for AVX2 */
    cmp $4, %rdi
    jl .L_scalar_loop_start
    
    /* Initialize AVX2 accumulator */
    vxorpd %ymm2, %ymm2, %ymm2   /* ymm2 = [0, 0, 0, 0] */
    
    /* Calculate number of 4-element chunks */
    mov %rdi, %rax
    shr $2, %rax                 /* rax = n / 4 */
    xor %rcx, %rcx               /* rcx = loop counter */
    
.L_avx2_loop:
    cmp %rax, %rcx
    jge .L_avx2_done
    
    /* Calculate address: x + rcx*32 (4 doubles * 8 bytes) */
    mov %rcx, %r8
    shl $5, %r8                  /* r8 = rcx * 32 */
    add %rsi, %r8                /* r8 = address of x[4*rcx] */
    
    /* Load 4 doubles */
    vmovupd (%r8), %ymm1         /* ymm1 = [x[i], x[i+1], x[i+2], x[i+3]] */
    
    /* Square and add to accumulator */
    vmulpd %ymm1, %ymm1, %ymm1   /* ymm1 = [x[i]^2, ...] */
    vaddpd %ymm1, %ymm2, %ymm2   /* ymm2 += ymm1 */
    
    inc %rcx
    jmp .L_avx2_loop
    
.L_avx2_done:
    /* Reduce ymm2 to a single value in xmm0 */
    /* Extract upper 128 bits into xmm1 */
    vextractf128 $1, %ymm2, %xmm1
    /* Add upper and lower 128-bit halves */
    addpd %xmm1, %xmm2           /* xmm2 = lower part now contains partial sums */
    
    /* Now reduce xmm2 (which has 2 doubles) to xmm0 (single double) */
    movapd %xmm2, %xmm1
    unpckhpd %xmm2, %xmm1        /* xmm1 = [xmm2[1], xmm2[1]] */
    addsd %xmm1, %xmm2           /* xmm2[0] = xmm2[0] + xmm2[1] */
    movsd %xmm2, %xmm0           /* Move to xmm0 */
    
    /* Calculate starting index for remaining elements */
    mov %rax, %rcx
    shl $2, %rcx                 /* rcx = (n/4)*4, the first unprocessed index */
    
    cmp %rcx, %rdi
    je .L_sqrt_result
    jmp .L_scalar_loop
    
.L_scalar_loop_start:
    xor %rcx, %rcx               /* rcx = 0 */
    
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
