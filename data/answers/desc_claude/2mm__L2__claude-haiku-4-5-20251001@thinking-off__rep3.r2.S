.globl mm2
.type mm2, @function
mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    /* Save arguments in preserved registers */
    mov %rdi, %r12           /* r12 = ni */
    mov %rsi, %r13           /* r13 = nj */
    mov %rdx, %r14           /* r14 = nk */
    mov %rcx, %r15           /* r15 = nl */
    movsd %xmm0, -8(%rbp)    /* save alpha */
    movsd %xmm1, -16(%rbp)   /* save beta */
    
    /* Load pointers from stack */
    mov 16(%rbp), %r8        /* r8 = tmp */
    mov 24(%rbp), %r9        /* r9 = A */
    mov 32(%rbp), %rbx       /* rbx = B */
    mov 40(%rbp), %r10       /* r10 = C */
    mov 48(%rbp), %r11       /* r11 = D */
    
    /* Compute tmp = alpha * A * B
     * tmp is ni x nj matrix
     */
    xor %rax, %rax           /* i = 0 */
.loop_i_ab:
    cmp %r12, %rax
    jge .end_loop_i_ab
    
    xor %rcx, %rcx           /* j = 0 */
.loop_j_ab:
    cmp %r13, %rcx
    jge .end_loop_j_ab
    
    /* Compute tmp[i*nj + j] = alpha * sum_k(A[i*nk + k] * B[k*nj + j]) */
    xorpd %xmm2, %xmm2      /* xmm2 = accumulator */
    
    xor %rdx, %rdx           /* k = 0 */
.loop_k_ab:
    cmp %r14, %rdx
    jge .end_loop_k_ab
    
    /* A[i*nk + k] at address r9 + (i*nk + k)*8 */
    mov %rax, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    movsd (%r9,%rsi,8), %xmm3
    
    /* B[k*nj + j] at address rbx + (k*nj + j)*8 */
    mov %rdx, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd (%rbx,%rsi,8), %xmm4
    
    /* Accumulate */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rdx
    jmp .loop_k_ab
    
.end_loop_k_ab:
    /* tmp[i*nj + j] = alpha * accumulator */
    movsd -8(%rbp), %xmm0   /* load alpha */
    mulsd %xmm0, %xmm2
    
    mov %rax, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd %xmm2, (%r8,%rsi,8)
    
    inc %rcx
    jmp .loop_j_ab
    
.end_loop_j_ab:
    inc %rax
    jmp .loop_i_ab
    
.end_loop_i_ab:
    /* Now compute D = tmp * C + beta * D
     * D is ni x nl, tmp is ni x nj, C is nj x nl
     */
    
    xor %rax, %rax           /* i = 0 */
.loop_i_cd:
    cmp %r12, %rax
    jge .end_loop_i_cd
    
    xor %rcx, %rcx           /* l = 0 */
.loop_l_cd:
    cmp %r15, %rcx
    jge .end_loop_l_cd
    
    /* Compute D[i*nl + l] = sum_j(tmp[i*nj + j] * C[j*nl + l]) + beta * D[i*nl + l] */
    xorpd %xmm2, %xmm2      /* xmm2 = accumulator for tmp*C */
    
    xor %rdx, %rdx           /* j = 0 */
.loop_j_cd:
    cmp %r13, %rdx
    jge .end_loop_j_cd
    
    /* tmp[i*nj + j] */
    mov %rax, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd (%r8,%rsi,8), %xmm3
    
    /* C[j*nl + l] */
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd (%r10,%rsi,8), %xmm4
    
    /* Accumulate */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rdx
    jmp .loop_j_cd
    
.end_loop_j_cd:
    /* D[i*nl + l] = tmp*C + beta * D[i*nl + l] */
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    
    movsd (%r11,%rsi,8), %xmm3   /* Load current D value */
    movsd -16(%rbp), %xmm0       /* Load beta */
    mulsd %xmm0, %xmm3
    addsd %xmm2, %xmm3
    
    movsd %xmm3, (%r11,%rsi,8)
    
    inc %rcx
    jmp .loop_l_cd
    
.end_loop_l_cd:
    inc %rax
    jmp .loop_i_cd
    
.end_loop_i_cd:
    /* Restore and return */
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
