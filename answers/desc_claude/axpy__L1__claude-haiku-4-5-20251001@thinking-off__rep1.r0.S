.global axpy
.text

/*
 * void axpy(long n, double a, const double *x, double *y)
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = n (number of elements)
 *   xmm0 = a (scalar double)
 *   rsi = x (pointer to input array)
 *   rdx = y (pointer to output array)
 */

axpy:
    /* Check if n <= 0 */
    cmp $0, %rdi
    jle .L_done
    
    /* Replicate scalar a into both lanes of xmm0 for AVX2 operations */
    /* xmm0 already contains a in the first lane */
    unpcklpd %xmm0, %xmm0    /* xmm0 = [a, a] */
    
    /* For AVX2, we want to use ymm registers (256-bit) */
    /* Convert xmm0 to ymm0 by inserting high 128 bits */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  /* ymm0 = [a, a, a, a] */
    
    /* Check if we can process 4 elements at a time (AVX2) */
    mov %rdi, %rax
    shr $2, %rax            /* rax = n / 4 */
    
    /* Process 4 doubles at a time using AVX2 if n >= 4 */
    test %rax, %rax
    jz .L_remainder
    
.L_avx2_loop:
    /* Load 4 elements from x */
    vmovupd (%rsi), %ymm1
    /* Load 4 elements from y */
    vmovupd (%rdx), %ymm2
    
    /* Compute: ymm2 = ymm0 * ymm1 + ymm2 */
    vfmadd231pd %ymm1, %ymm0, %ymm2
    
    /* Store result back to y */
    vmovupd %ymm2, (%rdx)
    
    /* Move to next 4 elements */
    add $32, %rsi            /* x += 4 doubles (32 bytes) */
    add $32, %rdx            /* y += 4 doubles (32 bytes) */
    
    dec %rax
    jnz .L_avx2_loop
    
.L_remainder:
    /* Handle remaining elements (0-3) */
    and $3, %rdi             /* rdi = n % 4 */
    jz .L_done
    
    /* Extract scalar a from xmm0 for scalar operations */
    movsd %xmm0, %xmm3       /* xmm3 = a */
    
.L_scalar_loop:
    /* Load one element from x */
    movsd (%rsi), %xmm1
    /* Load one element from y */
    movsd (%rdx), %xmm2
    
    /* Compute: xmm2 = xmm3 * xmm1 + xmm2 */
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm2
    
    /* Store result back to y */
    movsd %xmm2, (%rdx)
    
    /* Move to next element */
    add $8, %rsi
    add $8, %rdx
    
    dec %rdi
    jnz .L_scalar_loop
    
.L_done:
    ret
