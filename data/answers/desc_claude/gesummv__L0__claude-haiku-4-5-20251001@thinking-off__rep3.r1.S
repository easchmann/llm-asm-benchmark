.globl gesummv
.type gesummv, @function

/* void gesummv(long n, double alpha, double beta, const double *A, 
               const double *B, double *tmp, const double *x, double *y)
   
   rdi = n
   xmm0 = alpha (double)
   xmm1 = beta (double)
   rsi = A
   rdx = B
   rcx = tmp
   r8 = x
   r9 = y
*/

gesummv:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    
    /* Allocate space for alpha and beta on stack */
    sub $16, %rsp
    
    /* Save values */
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = A */
    movsd %xmm0, -16(%rbp)   /* alpha at -16 */
    movsd %xmm1, -24(%rbp)   /* beta at -24 */
    
    test %r12, %r12
    jle .L_end
    
    xor %r10, %r10           /* i = 0 */
    
.L_outer_loop:
    cmp %r10, %r12
    jge .L_end
    
    /* Initialize accumulators */
    xorpd %xmm2, %xmm2       /* tmp_acc */
    xorpd %xmm3, %xmm3       /* y_acc */
    
    xor %r11, %r11           /* j = 0 */
    
.L_inner_loop:
    cmp %r11, %r12
    jge .L_inner_end
    
    /* Calculate index i*n + j */
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    
    /* Load A[i*n+j] and x[j] */
    movsd (%r13,%rax,8), %xmm4     /* A[i*n+j] */
    movsd (%r8,%r11,8), %xmm5      /* x[j] */
    
    /* tmp_acc += A[i*n+j] * x[j] */
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm2
    
    /* y_acc += B[i*n+j] * x[j] */
    movsd (%rdx,%rax,8), %xmm7     /* B[i*n+j] */
    movsd %xmm7, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3
    
    inc %r11
    jmp .L_inner_loop
    
.L_inner_end:
    /* y[i] = alpha * tmp_acc + beta * y_acc */
    movsd -16(%rbp), %xmm0   /* alpha */
    movsd -24(%rbp), %xmm1   /* beta */
    
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4      /* alpha * tmp */
    
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5      /* beta * y */
    
    addsd %xmm4, %xmm5      /* final y value */
    
    /* Store tmp[i] and y[i] */
    movsd %xmm2, (%rcx,%r10,8)
    movsd %xmm5, (%r9,%r10,8)
    
    inc %r10
    jmp .L_outer_loop
    
.L_end:
    add $16, %rsp
    pop %r13
    pop %r12
    pop %rbp
    ret
