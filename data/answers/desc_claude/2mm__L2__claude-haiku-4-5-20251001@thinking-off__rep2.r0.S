/* x86-64 assembly implementation of mm2 function */
/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
             double *tmp, const double *A, const double *B, const double *C, double *D) */

/* System V x86-64 calling convention:
   rdi = ni
   rsi = nj
   rdx = nk
   rcx = nl
   r8  = alpha (xmm0)
   r9  = beta (xmm1)
   rsp+8 = tmp
   rsp+16 = A
   rsp+24 = B
   rsp+32 = C
   rsp+40 = D */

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
    mov %rdi, %r12       /* ni */
    mov %rsi, %r13       /* nj */
    mov %rdx, %r14       /* nk */
    mov %rcx, %r15       /* nl */
    movsd %xmm0, -8(%rbp) /* alpha */
    movsd %xmm1, -16(%rbp) /* beta */
    
    /* Load pointers from stack */
    mov 16(%rbp), %r8    /* tmp */
    mov 24(%rbp), %r9    /* A */
    mov 32(%rbp), %r10   /* B */
    mov 40(%rbp), %r11   /* C */
    mov 48(%rbp), %rax   /* D */
    
    /* Step 1: Compute tmp = alpha * A * B (ni x nj matrix)
       tmp[i][j] = alpha * sum(A[i][k] * B[k][j] for k in range(nk)) */
    
    xor %rbx, %rbx       /* i = 0 */
loop_i_ab:
    cmp %r12, %rbx
    jge done_ab
    
    xor %rcx, %rcx       /* j = 0 */
loop_j_ab:
    cmp %r13, %rcx
    jge next_i_ab
    
    /* Compute tmp[i][j] = alpha * sum(A[i][k] * B[k][j]) */
    xorpd %xmm2, %xmm2   /* accumulator */
    xor %rdx, %rdx       /* k = 0 */
    
loop_k_ab:
    cmp %r14, %rdx
    jge end_k_ab
    
    /* A[i][k] at offset: (i * nk + k) * 8 */
    mov %rbx, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    movsd (%r9, %rsi, 8), %xmm3
    
    /* B[k][j] at offset: (k * nj + j) * 8 */
    mov %rdx, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd (%r10, %rsi, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rdx
    jmp loop_k_ab
    
end_k_ab:
    movsd -8(%rbp), %xmm3 /* load alpha */
    mulsd %xmm3, %xmm2
    
    /* Store tmp[i][j] */
    mov %rbx, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    movsd %xmm2, (%r8, %rsi, 8)
    
    inc %rcx
    jmp loop_j_ab
    
next_i_ab:
    inc %rbx
    jmp loop_i_ab
    
done_ab:
    /* Step 2: Compute D = tmp * C + beta * D (ni x nl matrix)
       D[i][l] = sum(tmp[i][j] * C[j][l] for j in range(nj)) + beta * D[i][l] */
    
    xor %rbx, %rbx       /* i = 0 */
loop_i_cd:
    cmp %r12, %rbx
    jge done_all
    
    xor %rcx, %rcx       /* l = 0 */
loop_l_cd:
    cmp %r15, %rcx
    jge next_i_cd
    
    /* Compute sum(tmp[i][j] * C[j][l]) */
    xorpd %xmm2, %xmm2   /* accumulator */
    xor %rdx, %rdx       /* j = 0 */
    
loop_j_cd:
    cmp %r13, %rdx
    jge end_j_cd
    
    /* tmp[i][j] at offset: (i * nj + j) * 8 */
    mov %rbx, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd (%r8, %rsi, 8), %xmm3
    
    /* C[j][l] at offset: (j * nl + l) * 8 */
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    movsd (%r11, %rsi, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rdx
    jmp loop_j_cd
    
end_j_cd:
    /* D[i][l] = tmp_prod + beta * D[i][l] */
    mov %rbx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    
    movsd (%rax, %rsi, 8), %xmm3
    movsd -16(%rbp), %xmm4 /* load beta */
    mulsd %xmm4, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rax, %rsi, 8)
    
    inc %rcx
    jmp loop_l_cd
    
next_i_cd:
    inc %rbx
    jmp loop_i_cd
    
done_all:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
