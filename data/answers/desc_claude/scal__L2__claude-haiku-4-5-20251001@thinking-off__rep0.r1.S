/* x86-64 assembly implementation of scal function
 * void scal(long n, double a, double *x)
 * 
 * Calling convention (System V AMD64 ABI):
 * rdi = n (number of elements)
 * xmm0 = a (scalar, double precision)
 * rsi = x (pointer to array of doubles)
 */

.globl scal
.type scal, @function

scal:
    /* Handle n <= 0 case */
    cmpq $0, %rdi
    jle .scal_done
    
    /* rdi = n, xmm0 = a, rsi = x pointer */
    
    /* Check if we can use AVX2 (process 4 doubles at a time) */
    cmpq $4, %rdi
    jl .scal_scalar_loop
    
    /* Broadcast a to all 4 positions in ymm0 for AVX2 */
    vbroadcastsd %xmm0, %ymm0
    
    /* rax will be the loop counter for complete chunks of 4 */
    movq %rdi, %rax
    shrq $2, %rax           /* rax = n / 4 */
    movq %rsi, %rcx         /* rcx = pointer to x */
    
.scal_avx2_loop:
    /* Load 4 doubles and multiply by a */
    vmovupd 0(%rcx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 0(%rcx)
    
    /* Move to next 4 elements (4 * 8 bytes = 32 bytes) */
    addq $32, %rcx
    
    decq %rax
    jnz .scal_avx2_loop
    
    /* Handle remaining elements (0-3) */
    movq %rdi, %rax
    andq $3, %rax           /* rax = n % 4 */
    testq %rax, %rax
    jz .scal_done
    
    /* Process remaining scalars
     * rcx already points to the position after the last complete chunk
     */
    
.scal_scalar_loop:
    /* x[i] *= a */
    movsd (%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rcx)
    
    addq $8, %rcx
    decq %rax
    jnz .scal_scalar_loop
    
.scal_done:
    ret
