.globl gesummv
.type gesummv, @function

/* void gesummv(long n, double alpha, double beta, const double *A, 
   const double *B, double *tmp, const double *x, double *y)

   rdi = n
   xmm0 = alpha
   xmm1 = beta
   rsi = A
   rdx = B
   rcx = tmp
   r8 = x
   r9 = y
*/

gesummv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    /* Save arguments */
    mov %rdi, %r12           /* r12 = n */
    movsd %xmm0, -8(%rsp)    /* save alpha on stack */
    movsd %xmm1, -16(%rsp)   /* save beta on stack */
    sub $16, %rsp
    
    mov %rsi, %r13           /* r13 = A */
    mov %rdx, %r14           /* r14 = B */
    mov %rcx, %rbx           /* rbx = tmp */
    /* r8 = x (already in r8) */
    /* r9 = y (already in r9) */
    
    /* First, compute A*x -> tmp */
    xor %r10, %r10           /* r10 = i (row index) */
    
.loop_rows_A:
    cmp %r12, %r10
    jge .done_A_times_x
    
    /* Compute dot product of row i of A with x */
    xorpd %xmm2, %xmm2       /* xmm2 accumulates the dot product */
    xor %r11, %r11           /* r11 = j (column index) */
    
.loop_cols_A:
    cmp %r12, %r11
    jge .store_tmp_A
    
    /* Load A[i*n + j] */
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm3
    
    /* Load x[j] */
    movsd (%r8,%r11,8), %xmm4
    
    /* Multiply and accumulate */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .loop_cols_A
    
.store_tmp_A:
    /* Store result in tmp[i] */
    movsd %xmm2, (%rbx,%r10,8)
    
    inc %r10
    jmp .loop_rows_A
    
.done_A_times_x:
    /* Now compute B*x -> y (we'll scale both) */
    xor %r10, %r10           /* r10 = i (row index) */
    
.loop_rows_B:
    cmp %r12, %r10
    jge .done_B_times_x
    
    /* Compute dot product of row i of B with x */
    xorpd %xmm2, %xmm2       /* xmm2 accumulates the dot product */
    xor %r11, %r11           /* r11 = j (column index) */
    
.loop_cols_B:
    cmp %r12, %r11
    jge .store_y_B
    
    /* Load B[i*n + j] */
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm3
    
    /* Load x[j] */
    movsd (%r8,%r11,8), %xmm4
    
    /* Multiply and accumulate */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .loop_cols_B
    
.store_y_B:
    /* Scale by beta and store in y[i] */
    movsd -16(%rbp), %xmm3   /* Load beta */
    mulsd %xmm3, %xmm2
    movsd %xmm2, (%r9,%r10,8)
    
    inc %r10
    jmp .loop_rows_B
    
.done_B_times_x:
    /* Now add alpha*tmp to y */
    xor %r10, %r10           /* r10 = i */
    
.loop_final:
    cmp %r12, %r10
    jge .done_final
    
    /* Load tmp[i] */
    movsd (%rbx,%r10,8), %xmm2
    
    /* Load alpha */
    movsd -8(%rbp), %xmm3
    
    /* Scale by alpha */
    mulsd %xmm3, %xmm2
    
    /* Load y[i] */
    movsd (%r9,%r10,8), %xmm4
    
    /* Add */
    addsd %xmm2, %xmm4
    
    /* Store back to y[i] */
    movsd %xmm4, (%r9,%r10,8)
    
    inc %r10
    jmp .loop_final
    
.done_final:
    add $16, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
