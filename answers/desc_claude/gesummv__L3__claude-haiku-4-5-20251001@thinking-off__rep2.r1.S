/* x86-64 assembly implementation of gesummv
 * void gesummv(long n, double alpha, double beta, const double *A, 
 *              const double *B, double *tmp, const double *x, double *y)
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = n
 *   xmm0 = alpha (double)
 *   xmm1 = beta (double)
 *   rsi = A (pointer)
 *   rdx = B (pointer)
 *   rcx = tmp (pointer)
 *   r8 = x (pointer)
 *   r9 = y (pointer)
 */

.globl gesummv
.type gesummv, @function
gesummv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save FP arguments in callee-saved XMM registers */
    movsd %xmm0, %xmm14     /* xmm14 = alpha */
    movsd %xmm1, %xmm15     /* xmm15 = beta */
    
    /* Save other arguments */
    mov %rdi, %r12          /* r12 = n */
    mov %rsi, %r13          /* r13 = A */
    mov %rdx, %r14          /* r14 = B */
    mov %rcx, %rbx          /* rbx = tmp */
    mov %r8, %r10           /* r10 = x */
    mov %r9, %r11           /* r11 = y */
    
    /* Phase 1: Compute A*x and store in tmp */
    xor %r8, %r8            /* i = 0 */
    
.loop_i_ax:
    cmp %r12, %r8
    jge .end_loop_i_ax
    
    /* Compute dot product of row i of A with x */
    xorpd %xmm2, %xmm2      /* result = 0 */
    xor %r9, %r9            /* j = 0 */
    
.loop_j_ax:
    cmp %r12, %r9
    jge .end_loop_j_ax
    
    /* Load A[i*n + j] */
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    /* Load x[j] */
    movsd (%r10, %r9, 8), %xmm4
    
    /* Multiply and add */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r9
    jmp .loop_j_ax
    
.end_loop_j_ax:
    /* Store result in tmp[i] */
    movsd %xmm2, (%rbx, %r8, 8)
    
    inc %r8
    jmp .loop_i_ax
    
.end_loop_i_ax:
    /* Phase 2: Compute B*x scaled by beta, add alpha*tmp, store in y */
    xor %r8, %r8            /* i = 0 */
    
.loop_i_by:
    cmp %r12, %r8
    jge .end_loop_i_by
    
    /* Compute dot product of row i of B with x */
    xorpd %xmm2, %xmm2      /* result = 0 */
    xor %r9, %r9            /* j = 0 */
    
.loop_j_by:
    cmp %r12, %r9
    jge .end_loop_j_by
    
    /* Load B[i*n + j] */
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r14, %rax, 8), %xmm3
    
    /* Load x[j] */
    movsd (%r10, %r9, 8), %xmm4
    
    /* Multiply and add */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r9
    jmp .loop_j_by
    
.end_loop_j_by:
    /* xmm2 now contains B[i]*x */
    /* Multiply by beta */
    mulsd %xmm15, %xmm2
    
    /* Load tmp[i] and multiply by alpha */
    movsd (%rbx, %r8, 8), %xmm3
    mulsd %xmm14, %xmm3
    
    /* Add together: alpha*tmp[i] + beta*(B[i]*x) */
    addsd %xmm3, %xmm2
    
    /* Store in y[i] */
    movsd %xmm2, (%r11, %r8, 8)
    
    inc %r8
    jmp .loop_i_by
    
.end_loop_i_by:
    /* Restore registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gesummv, .-gesummv
