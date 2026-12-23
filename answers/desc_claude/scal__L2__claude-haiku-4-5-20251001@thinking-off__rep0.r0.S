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
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    
    /* Handle n <= 0 case */
    cmpq $0, %rdi
    jle .scal_done
    
    /* Replicate scalar a across xmm0 for AVX2 processing
     * xmm0 already contains 'a' as a double in the low 64 bits
     * We'll use it for both scalar and vector operations
     */
    
    /* Check if we can use AVX2 (process 4 doubles at a time) */
    cmpq $3, %rdi
    jle .scal_scalar_loop
    
    /* Broadcast a to all 4 positions in ymm0 for AVX2 */
    vbroadcastsd %xmm0, %ymm0
    
    /* Calculate number of 4-element chunks */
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
    
    /* Process remaining scalars */
    movq %rsi, %rcx
    movq %rdi, %rdx
    andq $-4, %rdx          /* Start of remainder = (n & ~3) */
    shlq $3, %rdx           /* Convert to byte offset */
    addq %rdx, %rcx         /* rcx points to first remaining element */
    
.scal_scalar_loop:
    /* x[i] *= a */
    movsd (%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rcx)
    
    addq $8, %rcx
    decq %rax
    jnz .scal_scalar_loop
    
.scal_done:
    /* Epilogue */
    popq %rbp
    ret
