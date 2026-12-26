/* nrm2 - compute the Euclidean norm (L2 norm) of a double vector */
/* double nrm2(long n, const double *x) */
/* rdi = n, rsi = x (pointer to doubles) */

.text
.globl nrm2

nrm2:
    /* Input: rdi = n (number of elements), rsi = x (pointer to double array) */
    /* Output: xmm0 = result (double) */
    
    /* Handle edge case: n <= 0 (shouldn't happen per spec, but safe) */
    cmp $0, %rdi
    jle .L_zero
    
    /* Initialize sum of squares to 0 */
    vxorpd %xmm0, %xmm0, %xmm0    /* xmm0 = 0.0 (will accumulate sum of squares) */
    
    /* Check if we can use AVX2 for 4 doubles at a time */
    cmp $4, %rdi
    jl .L_scalar_loop
    
    /* Prepare for vectorized loop (process 4 doubles at a time with AVX2) */
    vxorpd %ymm1, %ymm1, %ymm1    /* ymm1 = accumulator for sum of squares */
    mov %rdi, %rax
    shr $2, %rax                  /* rax = n / 4 */
    xor %rcx, %rcx                /* rcx = loop counter */
    
.L_avx2_loop:
    cmp %rax, %rcx
    jge .L_avx2_done
    
    /* Load 4 doubles */
    vmovupd (%rsi, %rcx, 32), %ymm2    /* ymm2 = [x[4*i], x[4*i+1], x[4*i+2], x[4*i+3]] */
    
    /* Multiply by themselves and add to accumulator */
    vmulpd %ymm2, %ymm2, %ymm2         /* ymm2 = [x[i]^2, ...] */
    vaddpd %ymm2, %ymm1, %ymm1         /* ymm1 += ymm2 */
    
    inc %rcx
    jmp .L_avx2_loop
    
.L_avx2_done:
    /* Sum the 4 doubles in ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2      /* xmm2 = upper 128 bits of ymm1 */
    vaddpd %xmm2, %xmm0, %xmm0         /* xmm0 += xmm2 */
    
    /* Extract and add the lower 128 bits */
    vcvtpd2ps %xmm1, %xmm3             /* convert to float temporarily to extract */
    vmovddup %xmm1, %xmm3              /* keep lower 128 bits */
    vaddpd %xmm3, %xmm0, %xmm0         /* add lower 128 bits */
    
    /* Actually, let me use a simpler horizontal add approach */
    /* Reset and redo the final summation */
    vxorpd %xmm0, %xmm0, %xmm0
    
    /* Add the elements of ymm1 horizontally */
    vmovupd %ymm1, -32(%rsp)            /* spill ymm1 */
    movsd -32(%rsp), %xmm0
    addsd -24(%rsp), %xmm0
    addsd -16(%rsp), %xmm0
    addsd -8(%rsp), %xmm0
    
    /* Process remaining elements (0-3) */
    mov %rdi, %rax
    and $3, %rax                  /* rax = n % 4 */
    mov %rdi, %rcx
    shr $2, %rcx
    shl $2, %rcx                  /* rcx = (n/4)*4 (number of elements already processed) */
    
    cmp $0, %rax
    je .L_done
    
.L_scalar_loop:
    cmp %rcx, %rdi
    jle .L_done
    
    /* Load one double and square it */
    movsd (%rsi, %rcx, 8), %xmm1        /* xmm1 = x[i] */
    mulsd %xmm1, %xmm1                  /* xmm1 = x[i]^2 */
    addsd %xmm1, %xmm0                  /* xmm0 += x[i]^2 */
    
    inc %rcx
    jmp .L_scalar_loop
    
.L_done:
    /* Take square root of the sum */
    sqrtsd %xmm0, %xmm0
    ret
    
.L_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret
