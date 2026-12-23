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
    sub $16, %rsp
    
    /* Arguments (System V x86-64 calling convention):
       rdi = ni
       rsi = nj
       rdx = nk
       rcx = nl
       r8 = alpha (double, passed in xmm0)
       r9 = beta (double, passed in xmm1)
       16(%rbp) = tmp
       24(%rbp) = A
       32(%rbp) = B
       40(%rbp) = C
       48(%rbp) = D */
    
    /* Save floating point values */
    movsd %xmm0, -8(%rbp)    /* alpha */
    movsd %xmm1, -16(%rbp)   /* beta */
    
    /* Load pointers from stack */
    mov 16(%rbp), %r8        /* tmp */
    mov 24(%rbp), %r9        /* A */
    mov 32(%rbp), %r10       /* B */
    mov 40(%rbp), %r11       /* C */
    mov 48(%rbp), %r12       /* D */
    
    /* ni, nj, nk, nl are still in rdi, rsi, rdx, rcx */
    
    /* Step 1: Compute tmp = alpha * A * B (ni x nj matrix) */
    xor %r13, %r13           /* i = 0 */
loop_i_ab:
    cmp %rdi, %r13
    jge done_ab
    
    xor %r14, %r14           /* j = 0 */
loop_j_ab:
    cmp %rsi, %r14
    jge next_i_ab
    
    /* Compute tmp[i][j] = alpha * sum(A[i][k] * B[k][j]) */
    xorpd %xmm2, %xmm2       /* accumulator */
    xor %r15, %r15           /* k = 0 */
    
loop_k_ab:
    cmp %rdx, %r15
    jge end_k_ab
    
    /* A[i][k] at offset: (i * nk + k) * 8 */
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    shl $3, %rax
    movsd (%r9, %rax), %xmm3
    
    /* B[k][j] at offset: (k * nj + j) * 8 */
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    shl $3, %rax
    movsd (%r10, %rax), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp loop_k_ab
    
end_k_ab:
    movsd -8(%rbp), %xmm3    /* load alpha */
    mulsd %xmm3, %xmm2
    
    /* Store tmp[i][j] */
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    shl $3, %rax
    movsd %xmm2, (%r8, %rax)
    
    inc %r14
    jmp loop_j_ab
    
next_i_ab:
    inc %r13
    jmp loop_i_ab
    
done_ab:
    /* Step 2: Compute D = tmp * C + beta * D (ni x nl matrix) */
    xor %r13, %r13           /* i = 0 */
loop_i_cd:
    cmp %rdi, %r13
    jge done_all
    
    xor %r14, %r14           /* l = 0 */
loop_l_cd:
    cmp %rcx, %r14
    jge next_i_cd
    
    /* Compute sum(tmp[i][j] * C[j][l]) */
    xorpd %xmm2, %xmm2       /* accumulator */
    xor %r15, %r15           /* j = 0 */
    
loop_j_cd:
    cmp %rsi, %r15
    jge end_j_cd
    
    /* tmp[i][j] at offset: (i * nj + j) * 8 */
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    shl $3, %rax
    movsd (%r8, %rax), %xmm3
    
    /* C[j][l] at offset: (j * nl + l) * 8 */
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    shl $3, %rax
    movsd (%r11, %rax), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp loop_j_cd
    
end_j_cd:
    /* D[i][l] = tmp_prod + beta * D[i][l] */
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    shl $3, %rax
    
    movsd (%r12, %rax), %xmm3
    movsd -16(%rbp), %xmm4   /* load beta */
    mulsd %xmm4, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r12, %rax)
    
    inc %r14
    jmp loop_l_cd
    
next_i_cd:
    inc %r13
    jmp loop_i_cd
    
done_all:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
