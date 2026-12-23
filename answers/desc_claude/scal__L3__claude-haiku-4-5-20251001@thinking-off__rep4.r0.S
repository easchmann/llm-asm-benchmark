/* x86-64 assembly implementation of scal function
 * void scal(long n, double a, double *x)
 * 
 * Arguments (System V calling convention):
 *   rdi = n (number of elements)
 *   xmm0 = a (scalar double value)
 *   rsi = x (pointer to array of doubles)
 */

.globl scal
.type scal, @function

scal:
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .L_end
    
    /* Broadcast the scalar value 'a' from xmm0 to all elements of a 256-bit register for AVX2 */
    /* xmm0 already contains the scalar double 'a' */
    
    /* Check if we can use AVX2 (process 4 doubles at a time = 32 bytes) */
    cmp $4, %rdi
    jl .L_sse2_loop
    
    /* Use AVX2: process 4 doubles per iteration */
    /* First, broadcast xmm0 to ymm1 (ymm1 will have 4 copies of the scalar) */
    vbroadcastsd %xmm0, %ymm1
    
    /* Calculate number of complete 4-element chunks */
    mov %rdi, %rax
    shr $2, %rax          /* rax = n / 4 */
    
.L_avx2_loop:
    cmp $0, %rax
    je .L_avx2_remainder
    
    /* Load 4 doubles (32 bytes) from x */
    vmovupd (%rsi), %ymm2
    
    /* Multiply by broadcast scalar */
    vmulpd %ymm1, %ymm2, %ymm2
    
    /* Store back */
    vmovupd %ymm2, (%rsi)
    
    /* Move to next 4 doubles */
    add $32, %rsi
    sub $1, %rax
    jmp .L_avx2_loop

.L_avx2_remainder:
    /* Handle remaining elements (0-3 elements) */
    mov %rdi, %rax
    and $3, %rax          /* rax = n % 4 */
    jz .L_end
    
    /* Fall through to SSE2 loop for remaining elements */

.L_sse2_loop:
    cmp $0, %rax
    je .L_end
    
    /* Load one double from x */
    movsd (%rsi), %xmm2
    
    /* Multiply by scalar in xmm0 */
    mulsd %xmm0, %xmm2
    
    /* Store back */
    movsd %xmm2, (%rsi)
    
    /* Move to next double */
    add $8, %rsi
    sub $1, %rax
    jmp .L_sse2_loop

.L_end:
    ret

.size scal, .-scal
