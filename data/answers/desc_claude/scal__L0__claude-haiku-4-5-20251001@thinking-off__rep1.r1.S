/* x86-64 assembly implementation of scal function
 * void scal(long n, double a, double *x)
 * 
 * Arguments (System V calling convention):
 * rdi = n (number of elements)
 * xmm0 = a (scalar double value)
 * rsi = x (pointer to array of doubles)
 */

.globl scal
.type scal, @function

scal:
    /* Handle edge case: n <= 0 */
    cmp $0, %rdi
    jle .done
    
    /* Check if we can use AVX2 for vectorized operations */
    cmp $4, %rdi
    jl .scalar_loop
    
    /* Broadcast scalar 'a' to all lanes of ymm0 for AVX2 operations */
    vbroadcastsd %xmm0, %ymm0
    
    /* Calculate number of complete 4-element blocks (4 doubles = 32 bytes) */
    mov %rdi, %rax
    shr $2, %rax        /* rax = n / 4 */
    
    xor %rcx, %rcx      /* rcx = loop counter */
    
.avx2_loop:
    cmp %rcx, %rax
    jle .remaining
    
    /* Load 4 doubles (32 bytes) from x[rcx*4]
     * Address = rsi + rcx*4*8 = rsi + rcx*32
     * Using scale factor 8: (%rsi, %rcx, 8) with offset rcx*4*8
     * We can compute: (%rsi, %rcx, 8) but need to use a different approach
     * Instead: load from rsi + (rcx*4)*8 = rsi + rcx*32
     * Calculate offset in rax: rax = rcx * 32
     */
    mov %rcx, %rax
    sal $5, %rax        /* rax = rcx * 32 */
    vmovupd (%rsi, %rax), %ymm1
    
    /* Multiply by broadcast scalar */
    vmulpd %ymm0, %ymm1, %ymm1
    
    /* Store result back */
    vmovupd %ymm1, (%rsi, %rax)
    
    inc %rcx
    jmp .avx2_loop
    
.remaining:
    /* Handle remaining elements (0-3 doubles) */
    mov %rdi, %rax
    and $3, %rax        /* rax = n % 4 */
    jz .done
    
    /* Calculate starting index for remaining elements */
    mov %rdi, %rcx
    sub %rax, %rcx      /* rcx = n - (n%4) = start index for remaining */
    
.scalar_loop:
    cmp %rcx, %rdi
    jle .done
    
    /* Load one double from x[rcx] */
    movsd (%rsi, %rcx, 8), %xmm1
    
    /* Multiply by scalar */
    mulsd %xmm0, %xmm1
    
    /* Store result back */
    movsd %xmm1, (%rsi, %rcx, 8)
    
    inc %rcx
    jmp .scalar_loop
    
.done:
    vzeroupper           /* Clear upper bits of ymm registers */
    ret
