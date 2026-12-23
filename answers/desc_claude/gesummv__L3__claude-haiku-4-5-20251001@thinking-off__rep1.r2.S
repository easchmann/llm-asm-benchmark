.globl gesummv
.type gesummv, @function

/* void gesummv(long n, double alpha, double beta, const double *A, 
   const double *B, double *tmp, const double *x, double *y)

   rdi = n
   xmm0 = alpha
   xmm1 = beta
   rcx = A
   r8 = B
   r9 = tmp
   [rsp+8] = x (after call, before any push)
   [rsp+16] = y
*/

gesummv:
    push %rbp
    mov %rsp, %rbp
    
    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    sub $16, %rsp
    
    /* Save arguments */
    mov %rdi, %r12           /* r12 = n */
    movsd %xmm0, -8(%rbp)    /* save alpha on stack */
    movsd %xmm1, -16(%rbp)   /* save beta on stack */
    
    mov %rcx, %r13           /* r13 = A */
    mov %r8, %r14            /* r14 = B */
    mov %r9, %rbx            /* rbx = tmp */
    
    /* Get x and y from stack (after push rbp, we need +16) */
    mov 16(%rbp), %r10       /* r10 = x */
    mov 24(%rbp), %r11       /* r11 = y */
    
    /* First, compute A*x -> tmp */
    xor %rcx, %rcx           /* rcx = i (row index) */
    
.loop_rows_A:
    cmp %r12, %rcx
    jge .done_A_times_x
    
    /* Compute dot product of row i of A with x */
    xorpd %xmm2, %xmm2       /* xmm2 accumulates the dot product */
    xor %r8, %r8             /* r8 = j (column index) */
    
.loop_cols_A:
    cmp %r12, %r8
    jge .store_tmp_A
    
    /* Load A[i*n + j] */
    mov %rcx, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r13,%rax,8), %xmm3
    
    /* Load x[j] */
    movsd (%r10,%r8,8), %xmm4
    
    /* Multiply and accumulate */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r8
    jmp .loop_cols_A
    
.store_tmp_A:
    /* Store result in tmp[i] */
    movsd %xmm2, (%rbx,%rcx,8)
    
    inc %rcx
    jmp .loop_rows_A
    
.done_A_times_x:
    /* Now compute B*x -> y (we'll scale both) */
    xor %rcx, %rcx           /* rcx = i (row index) */
    
.loop_rows_B:
    cmp %r12, %rcx
    jge .done_B_times_x
    
    /* Compute dot product of row i of B with x */
    xorpd %xmm2, %xmm2       /* xmm2 accumulates the dot product */
    xor %r8, %r8             /* r8 = j (column index) */
    
.loop_cols_B:
    cmp %r12, %r8
    jge .store_y_B
    
    /* Load B[i*n + j] */
    mov %rcx, %rax
    imul %r12, %rax
    add %r8, %rax
    movsd (%r14,%rax,8), %xmm3
    
    /* Load x[j] */
    movsd (%r10,%r8,8), %xmm4
    
    /* Multiply and accumulate */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r8
    jmp .loop_cols_B
    
.store_y_B:
    /* Scale by beta and store in y[i] */
    movsd -16(%rbp), %xmm3   /* Load beta */
    mulsd %xmm3, %xmm2
    movsd %xmm2, (%r11,%rcx,8)
    
    inc %rcx
    jmp .loop_rows_B
    
.done_B_times_x:
    /* Now add alpha*tmp to y */
    xor %rcx, %rcx           /* rcx = i */
    
.loop_final:
    cmp %r12, %rcx
    jge .done_final
    
    /* Load tmp[i] */
    movsd (%rbx,%rcx,8), %xmm2
    
    /* Load alpha */
    movsd -8(%rbp), %xmm3
    
    /* Scale by alpha */
    mulsd %xmm3, %xmm2
    
    /* Load y[i] */
    movsd (%r11,%rcx,8), %xmm4
    
    /* Add */
    addsd %xmm2, %xmm4
    
    /* Store back to y[i] */
    movsd %xmm4, (%r11,%rcx,8)
    
    inc %rcx
    jmp .loop_final
    
.done_final:
    add $16, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
