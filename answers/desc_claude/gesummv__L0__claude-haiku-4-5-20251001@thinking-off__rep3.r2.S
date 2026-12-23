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
    test %rdi, %rdi
    jle .L_end
    
    xor %r10, %r10           /* i = 0 */
    
.L_outer_loop:
    cmp %r10, %rdi
    jge .L_end
    
    /* Initialize accumulators */
    xorpd %xmm2, %xmm2       /* tmp_acc */
    xorpd %xmm3, %xmm3       /* y_acc */
    
    xor %r11, %r11           /* j = 0 */
    
.L_inner_loop:
    cmp %r11, %rdi
    jge .L_inner_end
    
    /* Calculate index i*n + j */
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax
    
    /* Load A[i*n+j] and x[j] */
    movsd (%rsi,%rax,8), %xmm4     /* A[i*n+j] */
    movsd (%r8,%r11,8), %xmm5      /* x[j] */
    
    /* tmp_acc += A[i*n+j] * x[j] */
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm2
    
    /* Load B[i*n+j] and compute y_acc */
    movsd (%rdx,%rax,8), %xmm7     /* B[i*n+j] */
    movsd %xmm7, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3
    
    inc %r11
    jmp .L_inner_loop
    
.L_inner_end:
    /* y[i] = alpha * tmp_acc + beta * y_acc */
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
    ret
