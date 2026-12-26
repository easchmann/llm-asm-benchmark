.globl axpy
.type axpy, @function

/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * Arguments (System V x86-64 calling convention):
 *   rdi = n (number of elements)
 *   xmm0 = a (scalar, double)
 *   rsi = x (pointer to input vector)
 *   rdx = y (pointer to output vector)
 *
 * Computes: y = a*x + y
 */

axpy:
    push %rbp
    mov %rsp, %rbp
    
    /* Check if n <= 0 */
    cmp $0, %rdi
    jle .axpy_done
    
    /* Check if we can use AVX2 (4 doubles at a time) */
    cmp $4, %rdi
    jl .axpy_scalar_loop
    
    /* Broadcast scalar 'a' to all elements of ymm0 */
    vbroadcastsd %xmm0, %ymm0
    
    /* Process 4 doubles at a time using AVX2 */
    mov $0, %rcx              /* loop counter */
    lea (%rdi), %r8           /* r8 = n */
    sub $3, %r8               /* r8 = n - 3 (last index we can safely process with 4 elements) */
    
.axpy_avx2_loop:
    cmp %r8, %rcx
    jg .axpy_scalar_cleanup
    
    /* Load 4 elements from x and y */
    vmovupd (%rsi, %rcx, 8), %ymm1  /* ymm1 = x[rcx..rcx+3] */
    vmovupd (%rdx, %rcx, 8), %ymm2  /* ymm2 = y[rcx..rcx+3] */
    
    /* Compute a*x */
    vmulpd %ymm0, %ymm1, %ymm1      /* ymm1 = a * x */
    
    /* Compute a*x + y */
    vaddpd %ymm2, %ymm1, %ymm1      /* ymm1 = a*x + y */
    
    /* Store result back to y */
    vmovupd %ymm1, (%rdx, %rcx, 8)
    
    /* Move to next 4 elements */
    add $4, %rcx
    jmp .axpy_avx2_loop
    
.axpy_scalar_cleanup:
    /* Process remaining elements (0-3) with scalar operations */
    cmp %rdi, %rcx
    jge .axpy_done
    
.axpy_scalar_loop:
    /* Load one double from x and y */
    movsd (%rsi, %rcx, 8), %xmm1   /* xmm1 = x[rcx] */
    movsd (%rdx, %rcx, 8), %xmm2   /* xmm2 = y[rcx] */
    
    /* Compute a*x */
    mulsd %xmm0, %xmm1             /* xmm1 = a * x[rcx] */
    
    /* Compute a*x + y */
    addsd %xmm2, %xmm1             /* xmm1 = a*x[rcx] + y[rcx] */
    
    /* Store result back to y */
    movsd %xmm1, (%rdx, %rcx, 8)
    
    /* Move to next element */
    inc %rcx
    cmp %rdi, %rcx
    jl .axpy_scalar_loop
    
.axpy_done:
    /* Clean up and return */
    vzeroupper                      /* Zero upper 128 bits of YMM registers */
    pop %rbp
    ret

.size axpy, .-axpy
