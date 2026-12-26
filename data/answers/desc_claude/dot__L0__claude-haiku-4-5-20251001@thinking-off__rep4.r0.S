.globl dot
.type dot, @function

/*
 * x86-64 System V ABI calling convention:
 * rdi = n (number of elements)
 * rsi = x (pointer to first double array)
 * rdx = y (pointer to second double array)
 * Return value in xmm0 (double)
 */

dot:
    /* Handle n <= 0 (shouldn't happen per spec, but safe) */
    test    %rdi, %rdi
    jle     .L_return_zero
    
    /* Initialize accumulator to 0.0 */
    xorpd   %xmm0, %xmm0
    
    /* Check if we can use AVX2 (process 4 doubles at a time) */
    cmp     $4, %rdi
    jl      .L_scalar_loop
    
    /* AVX2 loop: process 4 doubles per iteration */
    xorpd   %xmm1, %xmm1    /* accumulator for 4 products */
    mov     %rdi, %rax      /* rax = remaining count */
    shr     $2, %rax        /* rax = number of 4-element iterations */
    
.L_avx2_loop:
    vmovupd (%rsi), %ymm2   /* load 4 doubles from x */
    vmovupd (%rdx), %ymm3   /* load 4 doubles from y */
    vfmadd231pd %ymm3, %ymm2, %ymm1  /* ymm1 += ymm2 * ymm3 */
    
    add     $32, %rsi       /* x += 4 (4 * 8 bytes) */
    add     $32, %rdx       /* y += 4 (4 * 8 bytes) */
    
    dec     %rax
    jnz     .L_avx2_loop
    
    /* Horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2
    addpd   %xmm2, %xmm1
    movapd  %xmm1, %xmm0
    unpckhpd %xmm0, %xmm2
    addsd   %xmm2, %xmm0
    
    /* Check if there are remaining elements (n % 4) */
    and     $3, %rdi
    je      .L_done
    
.L_scalar_loop:
    /* Process remaining elements one at a time */
    movsd   (%rsi), %xmm2   /* load x[i] */
    movsd   (%rdx), %xmm3   /* load y[i] */
    mulsd   %xmm3, %xmm2    /* xmm2 = x[i] * y[i] */
    addsd   %xmm2, %xmm0    /* xmm0 += product */
    
    add     $8, %rsi        /* x++ */
    add     $8, %rdx        /* y++ */
    
    dec     %rdi
    jnz     .L_scalar_loop
    
.L_done:
    vzeroupper              /* Clear upper 128 bits of ymm registers */
    ret
    
.L_return_zero:
    xorpd   %xmm0, %xmm0
    ret
