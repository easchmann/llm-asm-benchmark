.globl axpy
.type axpy, @function

/*
 * void axpy(long n, double a, const double *x, double *y)
 * 
 * System V AMD64 ABI calling convention:
 * rdi = n (number of elements)
 * xmm0 = a (scalar double)
 * rsi = x (pointer to input vector)
 * rdx = y (pointer to output vector)
 *
 * Compute: y[i] = y[i] + a * x[i] for i = 0..n-1
 */

axpy:
    cmp $0, %rdi            /* Check if n <= 0 */
    jle .done
    
    /* Broadcast scalar a to all lanes of a vector for SIMD operations */
    /* xmm0 already contains a as a double */
    
    /* We'll use AVX2 to process 4 doubles at a time (256-bit / 64-bit = 4) */
    /* First, broadcast a to a 256-bit register */
    vbroadcastsd %xmm0, %ymm0  /* ymm0 = [a, a, a, a] */
    
    mov $0, %rax            /* Index counter */
    
.loop_avx2:
    /* Process 4 elements at a time if we have at least 4 left */
    cmp $4, %rdi
    jl .loop_scalar
    
    /* Load 4 doubles from x */
    vmovupd (%rsi, %rax, 8), %ymm1
    
    /* Load 4 doubles from y */
    vmovupd (%rdx, %rax, 8), %ymm2
    
    /* Compute: ymm2 = ymm2 + a * ymm1 (fused multiply-add) */
    vfmadd231pd %ymm1, %ymm0, %ymm2
    
    /* Store result back to y */
    vmovupd %ymm2, (%rdx, %rax, 8)
    
    /* Process next 4 elements */
    add $4, %rax
    sub $4, %rdi
    jmp .loop_avx2
    
.loop_scalar:
    /* Handle remaining elements (0-3) one at a time */
    cmp $0, %rdi
    jle .done
    
    /* Load one double from x */
    movsd (%rsi, %rax, 8), %xmm1
    
    /* Load one double from y */
    movsd (%rdx, %rax, 8), %xmm2
    
    /* Compute: xmm2 = xmm2 + a * xmm1 */
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    
    /* Store result back to y */
    movsd %xmm2, (%rdx, %rax, 8)
    
    /* Move to next element */
    inc %rax
    dec %rdi
    jmp .loop_scalar
    
.done:
    vzeroupper              /* Clear upper 128 bits of YMM registers */
    ret

.size axpy, .-axpy
