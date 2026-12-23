/* x86-64 assembly implementation of scal function
 * void scal(long n, double a, double *x)
 * Arguments (System V calling convention):
 *   rdi = n (number of elements)
 *   xmm0 = a (scalar double)
 *   rsi = x (pointer to array of doubles)
 */

.section .text
.globl scal
.type scal, @function

scal:
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .L_done
    
    /* Check if we can use AVX2 (process 4 doubles at a time) */
    cmp $4, %rdi
    jl .L_scalar_loop
    
    /* Broadcast scalar 'a' to all elements of xmm0 (already in xmm0) */
    /* Use AVX2 to process 4 doubles at a time */
    
.L_avx2_loop:
    /* Load 4 doubles (32 bytes) from x */
    vmovupd (%rsi), %ymm1
    
    /* Multiply each double by scalar a (in xmm0) */
    vmulpd %xmm0, %ymm1, %ymm1
    
    /* Store result back to x */
    vmovupd %ymm1, (%rsi)
    
    /* Move to next 4 elements */
    add $32, %rsi
    sub $4, %rdi
    
    /* Check if we have at least 4 more elements */
    cmp $4, %rdi
    jge .L_avx2_loop
    
    /* Handle remaining elements (0-3) with scalar loop */
    cmp $0, %rdi
    jle .L_done
    
.L_scalar_loop:
    /* Load one double from x */
    movsd (%rsi), %xmm1
    
    /* Multiply by scalar a */
    mulsd %xmm0, %xmm1
    
    /* Store result back */
    movsd %xmm1, (%rsi)
    
    /* Move to next element */
    add $8, %rsi
    dec %rdi
    
    /* Check if more elements to process */
    cmp $0, %rdi
    jg .L_scalar_loop
    
.L_done:
    ret

.size scal, .-scal
