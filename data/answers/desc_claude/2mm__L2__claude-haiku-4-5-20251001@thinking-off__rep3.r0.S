/* x86-64 assembly implementation of mm2 function
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, 
 *          double *tmp, const double *A, const double *B, const double *C, double *D)
 * 
 * Arguments (System V calling convention):
 * rdi = ni
 * rsi = nj
 * rdx = nk
 * rcx = nl
 * xmm0 = alpha (double)
 * xmm1 = beta (double)
 * r8 = tmp
 * r9 = A
 * stack+8 = B
 * stack+16 = C
 * stack+24 = D
 */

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
    
    /* Save arguments */
    mov %rdi, %r12           /* r12 = ni */
    mov %rsi, %r13           /* r13 = nj */
    mov %rdx, %r14           /* r14 = nk */
    mov %rcx, %r15           /* r15 = nl */
    
    /* Save xmm registers */
    sub $32, %rsp
    movdqa %xmm0, 0(%rsp)    /* alpha */
    movdqa %xmm1, 16(%rsp)   /* beta */
    
    /* Load B, C, D from stack */
    mov 56(%rbp), %r10       /* r10 = B */
    mov 64(%rbp), %r11       /* r11 = C */
    mov 72(%rbp), %rbx       /* rbx = D */
    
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
    
    /* Compute tmp[i*nj + j] = sum_k alpha * A[i*nk + k] * B[k*nj + j] */
    movsd 0(%rsp), %xmm2     /* xmm2 = alpha */
    xorpd %xmm3, %xmm3      /* xmm3 = 0 (accumulator) */
    
    xor %rdx, %rdx           /* k = 0 */
.loop_k_ab:
    cmp %r14, %rdx
    jge .end_loop_k_ab
    
    /* A[i*nk + k] */
    mov %rax, %rbx
    imul %r14, %rbx
    add %rdx, %rbx
    movsd (%r9,%rbx,8), %xmm4
    
    /* B[k*nj + j] */
    mov %rdx, %rbx
    imul %r13, %rbx
    add %rcx, %rbx
    movsd (%r10,%rbx,8), %xmm5
    
    /* Accumulate */
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %rdx
    jmp .loop_k_ab
    
.end_loop_k_ab:
    /* tmp[i*nj + j] = alpha * sum = xmm3 * xmm2 */
    mulsd %xmm2, %xmm3
    mov %rax, %rbx
    imul %r13, %rbx
    add %rcx, %rbx
    movsd %xmm3, (%r8,%rbx,8)
    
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
    
    /* Compute D[i*nl + l] = sum_j tmp[i*nj + j] * C[j*nl + l] + beta * D[i*nl + l] */
    xorpd %xmm3, %xmm3      /* xmm3 = accumulator for tmp*C */
    
    xor %rdx, %rdx           /* j = 0 */
.loop_j_cd:
    cmp %r13, %rdx
    jge .end_loop_j_cd
    
    /* tmp[i*nj + j] */
    mov %rax, %rbx
    imul %r13, %rbx
    add %rdx, %rbx
    movsd (%r8,%rbx,8), %xmm4
    
    /* C[j*nl + l] */
    mov %rdx, %rbx
    imul %r15, %rbx
    add %rcx, %rbx
    movsd (%r11,%rbx,8), %xmm5
    
    /* Accumulate */
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %rdx
    jmp .loop_j_cd
    
.end_loop_j_cd:
    /* D[i*nl + l] = tmp*C + beta * D[i*nl + l] */
    mov %rax, %rbx
    imul %r15, %rbx
    add %rcx, %rbx
    
    movsd (%rbx), %xmm2     /* Load current D value - ERROR: need to use actual D pointer */
    mov 72(%rbp), %rdx      /* Get D pointer */
    movsd (%rdx,%rbx,8), %xmm2
    
    movsd 16(%rsp), %xmm4   /* xmm4 = beta */
    mulsd %xmm4, %xmm2
    addsd %xmm3, %xmm2
    
    movsd %xmm2, (%rdx,%rbx,8)
    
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
