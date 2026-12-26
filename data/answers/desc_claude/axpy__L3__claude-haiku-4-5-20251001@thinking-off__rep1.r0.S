/* x86-64 assembly implementation of axpy function
 * void axpy(long n, double a, const double *x, double *y)
 * 
 * rdi = n (number of elements)
 * xmm0 = a (scalar multiplier)
 * rsi = x (input vector pointer)
 * rdx = y (input/output vector pointer)
 */

.globl axpy
.type axpy, @function
axpy:
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .done
    
    /* Use AVX2 for vectorized computation when possible */
    /* We'll process 4 doubles at a time (256-bit AVX2 = 4 * 64-bit doubles) */
    
    /* Broadcast scalar 'a' to all elements in ymm0 */
    vbroadcastsd %xmm0, %ymm0
    
    mov %rdi, %rax          /* rax = n */
    xor %rcx, %rcx          /* rcx = loop counter / index */
    
    /* Calculate number of 4-element chunks */
    mov %rax, %r8
    shr $2, %r8             /* r8 = n / 4 (number of full 256-bit chunks) */
    
    /* Process 4 doubles at a time */
    test %r8, %r8
    jz .remainder
    
.loop_avx2:
    /* Load 4 elements from x */
    vmovupd (%rsi, %rcx, 8), %ymm1
    
    /* Load 4 elements from y */
    vmovupd (%rdx, %rcx, 8), %ymm2
    
    /* Multiply x by a: ymm1 = ymm1 * ymm0 */
    vmulpd %ymm0, %ymm1, %ymm1
    
    /* Add to y: ymm2 = ymm2 + ymm1 */
    vaddpd %ymm1, %ymm2, %ymm2
    
    /* Store result back to y */
    vmovupd %ymm2, (%rdx, %rcx, 8)
    
    /* Move to next 4 elements */
    add $4, %rcx
    
    /* Check if we have more full chunks */
    cmp %rcx, %r8
    jg .loop_avx2
    
.remainder:
    /* Handle remaining elements (0-3 elements) */
    mov %rax, %r9
    and $3, %r9             /* r9 = n % 4 (remaining elements) */
    
    test %r9, %r9
    jz .done
    
    /* Process remaining elements with scalar operations */
.loop_scalar:
    movsd (%rsi, %rcx, 8), %xmm1    /* Load x[i] */
    mulsd %xmm0, %xmm1              /* Multiply by a */
    addsd (%rdx, %rcx, 8), %xmm1    /* Add y[i] */
    movsd %xmm1, (%rdx, %rcx, 8)    /* Store back to y[i] */
    
    inc %rcx
    cmp %rcx, %rax
    jg .loop_scalar
    
.done:
    vzeroupper                      /* Clear upper bits of YMM registers */
    ret
