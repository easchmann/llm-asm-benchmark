.globl gesummv
.text

/*
 * void gesummv(long n, double alpha, double beta, const double *A, 
 *              const double *B, double *tmp, const double *x, double *y)
 *
 * Arguments (System V AMD64 ABI):
 * rdi = n
 * xmm0 = alpha
 * xmm1 = beta
 * rsi = A
 * rdx = B
 * rcx = tmp
 * r8 = x
 * r9 = y
 */

gesummv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments for later use */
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
    
    xor %r11, %r11          /* r11 = i = 0 */
    
    /* Main loop over rows */
.loop_i:
    cmp %r11, %r12
    jle .done
    
    /* Initialize tmp[i] = 0.0 and y[i] = 0.0 */
    pxor %xmm2, %xmm2       /* xmm2 = 0.0 (tmp accumulator) */
    pxor %xmm3, %xmm3       /* xmm3 = 0.0 (y accumulator) */
    
    xor %rcx, %rcx          /* rcx = j = 0 */
    
    /* Inner loop over columns */
.loop_j:
    cmp %rcx, %r12
    jle .end_loop_j
    
    /* Calculate A[i*n + j] offset */
    mov %r11, %rax
    imul %r12, %rax         /* rax = i * n */
    add %rcx, %rax          /* rax = i * n + j */
    shl $3, %rax            /* rax = (i*n + j) * 8 (offset in bytes) */
    
    /* Load A[i*n + j] and x[j] */
    movsd (%r13, %rax), %xmm4   /* xmm4 = A[i*n + j] */
    movsd (%rbx, %rcx, 8), %xmm5 /* xmm5 = x[j] */
    
    /* tmp[i] += A[i*n + j] * x[j] */
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    
    /* Load B[i*n + j] */
    movsd (%r14, %rax), %xmm4   /* xmm4 = B[i*n + j] */
    
    /* y[i] += B[i*n + j] * x[j] */
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %rcx
    jmp .loop_j
    
.end_loop_j:
    /* tmp[i] = xmm2 (already computed) */
    mov %r11, %rax
    shl $3, %rax            /* rax = i * 8 */
    movsd %xmm2, (%r15, %rax)   /* tmp[i] = xmm2 */
    
    /* y[i] = alpha * tmp[i] + beta * y[i] */
    movsd -16(%rsp), %xmm0  /* Load alpha */
    movsd -8(%rsp), %xmm1   /* Load beta */
    
    mulsd %xmm2, %xmm0      /* xmm0 = alpha * tmp[i] */
    mulsd %xmm3, %xmm1      /* xmm1 = beta * y[i] */
    addsd %xmm1, %xmm0      /* xmm0 = alpha * tmp[i] + beta * y[i] */
    
    movsd %xmm0, (%r10, %rax)   /* y[i] = result */
    
    inc %r11
    jmp .loop_i
    
.done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
