.globl gesummv
.type gesummv, @function

/* void gesummv(long n, double alpha, double beta, const double *A, 
               const double *B, double *tmp, const double *x, double *y)
   
   rdi = n
   xmm0 = alpha (double)
   xmm1 = beta (double)
   rdx = A
   rcx = B
   r8 = tmp
   r9 = x
   rsp+8 = y
*/

gesummv:
    push %rbp
    mov %rsp, %rbp
    push %r12
    
    test %rdi, %rdi
    jle .L_end
    
    mov 16(%rbp), %r10       /* y (was at rsp+8, now at rbp+16 after push) */
    
    xor %r12, %r12           /* i = 0 */
    
    /* alpha in xmm0, beta in xmm1 */
    
.L_outer_loop:
    cmp %r12, %rdi
    jge .L_end
    
    /* Initialize accumulators */
    xorpd %xmm2, %xmm2       /* tmp_acc */
    xorpd %xmm3, %xmm3       /* y_acc */
    
    xor %r13, %r13           /* j = 0 */
    
.L_inner_loop:
    cmp %r13, %rdi
    jge .L_inner_end
    
    /* Calculate index i*n + j */
    mov %r12, %rax
    imul %rdi, %rax
    add %r13, %rax
    
    /* Load A[i*n+j] and x[j] */
    movsd (%rdx,%rax,8), %xmm4     /* A[i*n+j] */
    movsd (%r9,%r13,8), %xmm5      /* x[j] */
    
    /* tmp_acc += A[i*n+j] * x[j] */
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm2
    
    /* Load B[i*n+j] and compute y_acc */
    movsd (%rcx,%rax,8), %xmm7     /* B[i*n+j] */
    movsd %xmm7, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3
    
    inc %r13
    jmp .L_inner_loop
    
.L_inner_end:
    /* y[i] = alpha * tmp_acc + beta * y_acc */
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4      /* alpha * tmp */
    
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5      /* beta * y */
    
    addsd %xmm4, %xmm5      /* final y value */
    
    /* Store tmp[i] and y[i] */
    movsd %xmm2, (%r8,%r12,8)
    movsd %xmm5, (%r10,%r12,8)
    
    inc %r12
    jmp .L_outer_loop
    
.L_end:
    pop %r12
    pop %rbp
    ret
