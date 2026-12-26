/* x86-64 assembly implementation of mm2 function */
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
    sub $16, %rsp          /* Allocate space for local variables */
    
    /* Arguments (System V calling convention):
       rdi = ni
       rsi = nj
       rdx = nk
       rcx = nl
       r8  = alpha (double)
       r9  = beta (double)
       stack: tmp, A, B, C, D */
    
    /* Save floating point values */
    movsd %xmm0, -24(%rbp)   /* alpha */
    movsd %xmm1, -32(%rbp)   /* beta */
    
    /* Load pointers from stack */
    mov 16(%rbp), %r12      /* tmp */
    mov 24(%rbp), %r13      /* A */
    mov 32(%rbp), %r14      /* B */
    mov 40(%rbp), %r15      /* C */
    mov 48(%rbp), %rbx      /* D */
    
    /* Step 1: Compute tmp = alpha * A * B (ni x nj matrix) */
    xor %r10, %r10          /* i = 0 */
loop_i_ab:
    cmp %rdi, %r10
    jge done_ab
    
    xor %r11, %r11          /* j = 0 */
loop_j_ab:
    cmp %rsi, %r11
    jge next_i_ab
    
    /* Compute tmp[i][j] = alpha * sum(A[i][k] * B[k][j]) */
    xorpd %xmm2, %xmm2      /* accumulator */
    xor %rax, %rax          /* k = 0 */
    
loop_k_ab:
    cmp %rdx, %rax
    jge end_k_ab
    
    /* A[i][k] at offset: (i * nk + k) * 8 */
    mov %r10, %rcx
    imul %rdx, %rcx
    add %rax, %rcx
    imul $8, %rcx
    movsd (%r13, %rcx), %xmm3
    
    /* B[k][j] at offset: (k * nj + j) * 8 */
    mov %rax, %rcx
    imul %rsi, %rcx
    add %r11, %rcx
    imul $8, %rcx
    movsd (%r14, %rcx), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rax
    jmp loop_k_ab
    
end_k_ab:
    movsd -24(%rbp), %xmm3   /* load alpha */
    mulsd %xmm3, %xmm2
    
    /* Store tmp[i][j] */
    mov %r10, %rcx
    imul %rsi, %rcx
    add %r11, %rcx
    imul $8, %rcx
    movsd %xmm2, (%r12, %rcx)
    
    inc %r11
    jmp loop_j_ab
    
next_i_ab:
    inc %r10
    jmp loop_i_ab
    
done_ab:
    /* Step 2: Compute D = tmp * C + beta * D (ni x nl matrix) */
    xor %r10, %r10          /* i = 0 */
loop_i_cd:
    cmp %rdi, %r10
    jge done_all
    
    xor %r11, %r11          /* l = 0 */
loop_l_cd:
    cmp %rcx, %r11
    jge next_i_cd
    
    /* Compute sum(tmp[i][j] * C[j][l]) */
    xorpd %xmm2, %xmm2      /* accumulator */
    xor %rax, %rax          /* j = 0 */
    
loop_j_cd:
    cmp %rsi, %rax
    jge end_j_cd
    
    /* tmp[i][j] at offset: (i * nj + j) * 8 */
    mov %r10, %r8
    imul %rsi, %r8
    add %rax, %r8
    imul $8, %r8
    movsd (%r12, %r8), %xmm3
    
    /* C[j][l] at offset: (j * nl + l) * 8 */
    mov %rax, %r9
    imul %rcx, %r9
    add %r11, %r9
    imul $8, %r9
    movsd (%r15, %r9), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rax
    jmp loop_j_cd
    
end_j_cd:
    /* D[i][l] = tmp_prod + beta * D[i][l] */
    mov %r10, %r8
    imul %rcx, %r8
    add %r11, %r8
    imul $8, %r8
    
    movsd (%rbx, %r8), %xmm3
    movsd -32(%rbp), %xmm4  /* load beta */
    mulsd %xmm4, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx, %r8)
    
    inc %r11
    jmp loop_l_cd
    
next_i_cd:
    inc %r10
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
