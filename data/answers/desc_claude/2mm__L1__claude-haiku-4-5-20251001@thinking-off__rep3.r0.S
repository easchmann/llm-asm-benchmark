/* x86-64 assembly implementation of mm2 function
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C, double *D)
 * 
 * Argument mapping (System V AMD64 ABI):
 * rdi = ni
 * rsi = nj
 * rdx = nk
 * rcx = nl
 * xmm0 = alpha
 * xmm1 = beta
 * r8 = tmp
 * r9 = A
 * [rsp+8] = B
 * [rsp+16] = C
 * [rsp+24] = D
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
    movsd %xmm0, -8(%rbp)    /* save alpha on stack */
    movsd %xmm1, -16(%rbp)   /* save beta on stack */
    mov %r8, %rbx            /* rbx = tmp */
    
    /* Load B, C, D from stack */
    mov 16(%rbp), %r10       /* r10 = B */
    mov 24(%rbp), %r11       /* r11 = C */
    mov 32(%rbp), %rax       /* rax = D */
    /* r9 already has A */
    
    /* First loop: compute tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j]) */
    xor %r8, %r8             /* r8 = i counter */
    
loop_i_tmp:
    cmp %r12, %r8
    jge done_tmp
    
    xor %rcx, %rcx           /* rcx = j counter */
    
loop_j_tmp:
    cmp %r13, %rcx
    jge next_i_tmp
    
    /* Compute tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j]) */
    xorpd %xmm2, %xmm2       /* xmm2 = accumulator for dot product */
    xor %rdx, %rdx           /* rdx = k counter */
    
loop_k_tmp:
    cmp %r14, %rdx
    jge end_k_tmp
    
    /* A[i][k] is at A + i*nk + k */
    mov %r8, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    shl $3, %rsi
    movsd (%r9, %rsi), %xmm3 /* xmm3 = A[i][k] */
    
    /* B[k][j] is at B + k*nj + j */
    mov %rdx, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    movsd (%r10, %rsi), %xmm4 /* xmm4 = B[k][j] */
    
    mulsd %xmm4, %xmm3       /* xmm3 = A[i][k] * B[k][j] */
    addsd %xmm3, %xmm2       /* accumulate */
    
    inc %rdx
    jmp loop_k_tmp
    
end_k_tmp:
    /* Multiply by alpha and store in tmp[i][j] */
    movsd -8(%rbp), %xmm4    /* xmm4 = alpha */
    mulsd %xmm4, %xmm2
    
    /* Store tmp[i][j] */
    mov %r8, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    movsd %xmm2, (%rbx, %rsi)
    
    inc %rcx
    jmp loop_j_tmp
    
next_i_tmp:
    inc %r8
    jmp loop_i_tmp
    
done_tmp:
    /* Second loop: compute D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j]) */
    xor %r8, %r8             /* r8 = i counter */
    
loop_i_d:
    cmp %r12, %r8
    jge done_d
    
    xor %rcx, %rcx           /* rcx = j counter */
    
loop_j_d:
    cmp %r15, %rcx
    jge next_i_d
    
    /* Compute D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j]) */
    xorpd %xmm2, %xmm2       /* xmm2 = accumulator for dot product */
    xor %rdx, %rdx           /* rdx = k counter */
    
loop_k_d:
    cmp %r13, %rdx
    jge end_k_d
    
    /* tmp[i][k] is at tmp + i*nj + k */
    mov %r8, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    shl $3, %rsi
    movsd (%rbx, %rsi), %xmm3 /* xmm3 = tmp[i][k] */
    
    /* C[k][j] is at C + k*nl + j */
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    movsd (%r11, %rsi), %xmm4 /* xmm4 = C[k][j] */
    
    mulsd %xmm4, %xmm3       /* xmm3 = tmp[i][k] * C[k][j] */
    addsd %xmm3, %xmm2       /* accumulate */
    
    inc %rdx
    jmp loop_k_d
    
end_k_d:
    /* Load D[i][j], multiply by beta, and add sum */
    mov %r8, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    movsd (%rax, %rsi), %xmm3 /* xmm3 = D[i][j] */
    
    movsd -16(%rbp), %xmm4   /* xmm4 = beta */
    mulsd %xmm4, %xmm3       /* xmm3 = beta * D[i][j] */
    addsd %xmm2, %xmm3       /* xmm3 = beta * D[i][j] + sum */
    
    /* Store D[i][j] */
    movsd %xmm3, (%rax, %rsi)
    
    inc %rcx
    jmp loop_j_d
    
next_i_d:
    inc %r8
    jmp loop_i_d
    
done_d:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
