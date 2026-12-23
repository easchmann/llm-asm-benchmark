/* axpy: y = y + a*x
 * Arguments (System V x86-64):
 *   rdi = n (long)
 *   xmm0 = a (double)
 *   rsi = x (const double *)
 *   rdx = y (double *)
 */

.globl axpy
.type axpy, @function

axpy:
    /* Check if n <= 0 */
    cmp $0, %rdi
    jle .L_exit
    
    /* Broadcast scalar a to xmm0 (already contains a in low 64 bits) */
    /* xmm0 already has a in the low double */
    
    /* Check if we can use AVX2 (4 doubles per iteration) */
    cmp $4, %rdi
    jl .L_sse2_loop
    
    /* AVX2 path: process 4 doubles at a time */
    /* First, broadcast a to a 256-bit register */
    vshufpd $0, %xmm0, %xmm0, %xmm0  /* replicate a to both slots of xmm0 */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  /* extend to ymm0 with a in all 4 slots */
    
    xor %rcx, %rcx  /* index counter */
    
.L_avx2_loop:
    cmp %rdi, %rcx
    jge .L_exit
    
    /* Load 4 elements from x[rcx..rcx+3] */
    vmovupd (%rsi, %rcx, 8), %ymm1
    
    /* Load 4 elements from y[rcx..rcx+3] */
    vmovupd (%rdx, %rcx, 8), %ymm2
    
    /* Multiply x by a: ymm1 = a * x */
    vmulpd %ymm0, %ymm1, %ymm1
    
    /* Add to y: ymm2 = y + a*x */
    vaddpd %ymm1, %ymm2, %ymm2
    
    /* Store result back to y */
    vmovupd %ymm2, (%rdx, %rcx, 8)
    
    /* Advance by 4 doubles */
    add $4, %rcx
    jmp .L_avx2_loop

.L_sse2_loop:
    /* SSE2 path: process 2 doubles at a time */
    /* xmm0 contains a in the low 64 bits */
    /* Replicate a to both slots */
    shufpd $0, %xmm0, %xmm0
    
    xor %rcx, %rcx  /* index counter */
    
.L_sse2_loop_body:
    cmp %rdi, %rcx
    jge .L_exit
    
    /* Load 2 elements from x[rcx..rcx+1] */
    movupd (%rsi, %rcx, 8), %xmm1
    
    /* Load 2 elements from y[rcx..rcx+1] */
    movupd (%rdx, %rcx, 8), %xmm2
    
    /* Multiply x by a: xmm1 = a * x */
    mulpd %xmm0, %xmm1
    
    /* Add to y: xmm2 = y + a*x */
    addpd %xmm1, %xmm2
    
    /* Store result back to y */
    movupd %xmm2, (%rdx, %rcx, 8)
    
    /* Advance by 2 doubles */
    add $2, %rcx
    jmp .L_sse2_loop_body

.L_exit:
    /* Clear upper 256-bit part of ymm0 to avoid state leakage */
    vzeroupper
    ret
