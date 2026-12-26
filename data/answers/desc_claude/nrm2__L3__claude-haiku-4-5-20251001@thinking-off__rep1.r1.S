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
    
    /* Initialize accumulators */
    vxorpd %ymm0, %ymm0, %ymm0    /* ymm0 = accumulator for sum of squares */
    vxorpd %ymm1, %ymm1, %ymm1    /* ymm1 = secondary accumulator */
    
    /* Check if we can use AVX2 for 4 doubles at a time */
    cmp $4, %rdi
    jl .L_scalar_loop
    
    /* Prepare for vectorized loop (process 4 doubles at a time with AVX2) */
    mov %rdi, %rax
    shr $2, %rax                  /* rax = n / 4 (number of 4-element groups) */
    xor %rcx, %rcx                /* rcx = loop counter (in groups of 4) */
    
.L_avx2_loop:
    cmp %rax, %rcx
    jge .L_avx2_done
    
    /* Load 4 doubles: x[4*i], x[4*i+1], x[4*i+2], x[4*i+3] */
    mov %rcx, %r8
    shl $2, %r8                   /* r8 = 4 * rcx (element index) */
    vmovupd (%rsi, %r8, 8), %ymm2    /* ymm2 = [x[4*i], x[4*i+1], x[4*i+2], x[4*i+3]] */
    
    /* Multiply by themselves and add to accumulator */
    vmulpd %ymm2, %ymm2, %ymm2       /* ymm2 = [x[i]^2, ...] */
    vaddpd %ymm2, %ymm0, %ymm0       /* ymm0 += ymm2 */
    
    inc %rcx
    jmp .L_avx2_loop
    
.L_avx2_done:
    /* Sum the 4 doubles in ymm0 into xmm0 */
    /* Use horizontal addition to reduce ymm0 to a scalar */
    vextractf128 $1, %ymm0, %xmm1      /* xmm1 = upper 128 bits of ymm0 */
    vaddpd %xmm1, %xmm0, %xmm0         /* xmm0 = lower + upper */
    /* Now xmm0 has two doubles, add them horizontally */
    vunpckhpd %xmm0, %xmm0, %xmm1      /* xmm1 = [upper, upper] */
    addsd %xmm1, %xmm0                 /* xmm0 += upper element */
    
    /* Process remaining elements (0-3) */
    mov %rdi, %rcx
    shr $2, %rcx
    shl $2, %rcx                  /* rcx = (n/4)*4 (number of elements already processed) */
    
    cmp %rcx, %rdi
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
