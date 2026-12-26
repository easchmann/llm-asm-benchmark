.globl gesummv
.p2align 4
gesummv:
    /* Arguments (System V calling convention):
     * rdi = n
     * xmm0 = alpha
     * xmm1 = beta
     * rsi = A (n x n matrix, row-major)
     * rdx = B (n x n matrix, row-major)
     * rcx = tmp (scratch, length n)
     * r8 = x (input vector, length n)
     * r9 = y (output vector, length n)
     */
    
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp             /* Allocate 16 bytes for alpha and beta */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12            /* r12 = n */
    movsd %xmm0, -8(%rbp)     /* save alpha on stack */
    movsd %xmm1, -16(%rbp)    /* save beta on stack */
    mov %rsi, %r13            /* r13 = A */
    mov %rdx, %r14            /* r14 = B */
    mov %rcx, %r15            /* r15 = tmp */
    mov %r8, %rbx             /* rbx = x */
    /* r9 already has y */
    
    /* Compute tmp = A * x */
    xor %r10, %r10            /* r10 = i (row counter) */
.loop_i:
    cmp %r12, %r10
    jge .done_tmp
    
    /* tmp[i] = 0 */
    xorpd %xmm2, %xmm2        /* xmm2 = 0.0 */
    
    /* Compute dot product of A[i, :] with x */
    xor %r11, %r11            /* r11 = j (column counter) */
.loop_j:
    cmp %r12, %r11
    jge .next_i
    
    /* Compute A[i, j] * x[j] and add to xmm2 */
    /* A[i, j] is at A + (i * n + j) * 8 */
    mov %r10, %rax
    imul %r12, %rax           /* rax = i * n */
    add %r11, %rax            /* rax = i * n + j */
    movsd (%r13, %rax, 8), %xmm3    /* xmm3 = A[i, j] */
    
    /* x[j] is at x + j * 8 */
    movsd (%rbx, %r11, 8), %xmm4    /* xmm4 = x[j] */
    
    /* Multiply and add */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .loop_j
    
.next_i:
    /* Store tmp[i] = xmm2 */
    movsd %xmm2, (%r15, %r10, 8)
    inc %r10
    jmp .loop_i
    
.done_tmp:
    /* Compute y = alpha * tmp + beta * B * x */
    xor %r10, %r10            /* r10 = i (row counter) */
.loop_y:
    cmp %r12, %r10
    jge .done_y
    
    /* y[i] = alpha * tmp[i] + beta * (B[i, :] * x) */
    
    /* Load alpha and tmp[i] */
    movsd -8(%rbp), %xmm0     /* xmm0 = alpha */
    movsd (%r15, %r10, 8), %xmm2    /* xmm2 = tmp[i] */
    mulsd %xmm2, %xmm0        /* xmm0 = alpha * tmp[i] */
    
    /* Compute dot product of B[i, :] with x */
    xorpd %xmm3, %xmm3        /* xmm3 = 0.0 */
    xor %r11, %r11            /* r11 = j (column counter) */
.loop_bx:
    cmp %r12, %r11
    jge .accum_y
    
    /* Compute B[i, j] * x[j] and add to xmm3 */
    mov %r10, %rax
    imul %r12, %rax           /* rax = i * n */
    add %r11, %rax            /* rax = i * n + j */
    movsd (%r14, %rax, 8), %xmm4    /* xmm4 = B[i, j] */
    
    movsd (%rbx, %r11, 8), %xmm5    /* xmm5 = x[j] */
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r11
    jmp .loop_bx
    
.accum_y:
    /* y[i] = alpha * tmp[i] + beta * (B[i, :] * x) */
    movsd -16(%rbp), %xmm1    /* xmm1 = beta */
    mulsd %xmm3, %xmm1        /* xmm1 = beta * (B[i, :] * x) */
    addsd %xmm1, %xmm0        /* xmm0 = alpha * tmp[i] + beta * (B[i, :] * x) */
    
    /* Store y[i] */
    movsd %xmm0, (%r9, %r10, 8)
    
    inc %r10
    jmp .loop_y
    
.done_y:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $16, %rsp
    pop %rbp
    ret
