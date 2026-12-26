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
    
    /* Save arguments */
    mov %rdi, %r12          /* r12 = n */
    movsd %xmm0, -8(%rsp)   /* Save alpha on stack */
    sub $8, %rsp
    movsd %xmm1, -8(%rsp)   /* Save beta on stack */
    sub $8, %rsp
    mov %rsi, %r13          /* r13 = A */
    mov %rdx, %r14          /* r14 = B */
    mov %rcx, %r15          /* r15 = tmp */
    mov %r8, %rbx           /* rbx = x */
    mov %r9, %r10           /* r10 = y */
    
    /* Compute A*x and store in tmp */
    xor %r11, %r11          /* i = 0 */
    
.loop_i:
    cmp %r12, %r11
    jge .end_loop_i
    
    /* Compute dot product of row i of A with x */
    xorpd %xmm2, %xmm2      /* result = 0 */
    xor %rcx, %rcx          /* j = 0 */
    
.loop_j:
    cmp %r12, %rcx
    jge .end_loop_j
    
    /* Load A[i*n + j] */
    mov %r11, %rax
    imul %r12, %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r13, %rax), %xmm3
    
    /* Load x[j] */
    mov %rcx, %rax
    shl $3, %rax
    movsd (%rbx, %rax), %xmm4
    
    /* Multiply and add */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rcx
    jmp .loop_j
    
.end_loop_j:
    /* Store result in tmp[i] */
    mov %r11, %rax
    shl $3, %rax
    movsd %xmm2, (%r15, %rax)
    
    inc %r11
    jmp .loop_i
    
.end_loop_i:
    /* Compute B*x and scale by beta, then add alpha*tmp to y */
    xor %r11, %r11          /* i = 0 */
    
.loop_i2:
    cmp %r12, %r11
    jge .end_loop_i2
    
    /* Compute dot product of row i of B with x */
    xorpd %xmm2, %xmm2      /* result = 0 */
    xor %rcx, %rcx          /* j = 0 */
    
.loop_j2:
    cmp %r12, %rcx
    jge .end_loop_j2
    
    /* Load B[i*n + j] */
    mov %r11, %rax
    imul %r12, %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r14, %rax), %xmm3
    
    /* Load x[j] */
    mov %rcx, %rax
    shl $3, %rax
    movsd (%rbx, %rax), %xmm4
    
    /* Multiply and add */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rcx
    jmp .loop_j2
    
.end_loop_j2:
    /* Load alpha and tmp[i] */
    movsd 16(%rsp), %xmm3   /* alpha */
    mov %r11, %rax
    shl $3, %rax
    movsd (%r15, %rax), %xmm4
    
    /* Multiply tmp[i] by alpha */
    mulsd %xmm4, %xmm3
    
    /* Load beta */
    movsd 8(%rsp), %xmm4
    
    /* Multiply B*x result by beta */
    mulsd %xmm4, %xmm2
    
    /* Add together */
    addsd %xmm3, %xmm2
    
    /* Store in y[i] */
    mov %r11, %rax
    shl $3, %rax
    movsd %xmm2, (%r10, %rax)
    
    inc %r11
    jmp .loop_i2
    
.end_loop_i2:
    /* Restore stack and registers */
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gesummv, .-gesummv
