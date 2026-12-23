/* x86-64 assembly implementation of mm3 function
 * Performs three matrix multiplications: E = A*B, F = C*D, G = E*F
 */

.globl mm3
.type mm3, @function

mm3:
    /* Arguments (System V AMD64 ABI):
     * rdi = ni
     * rsi = nj
     * rdx = nk
     * rcx = nl
     * r8  = nm
     * r9  = E (pointer)
     * Stack: F, C, D, G (in order from rbp+16, rbp+24, rbp+32, rbp+40)
     */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    /* Save arguments for later use */
    mov %rdi, %r12       /* ni */
    mov %rsi, %r13      /* nj */
    mov %rdx, %r14      /* nk */
    mov %rcx, %r15      /* nl */
    mov %r8, %rbx       /* nm */
    mov %r9, %r10       /* E */
    
    mov 16(%rbp), %r11  /* F */
    mov 24(%rbp), %rax  /* A */
    mov 32(%rbp), %rcx  /* B */
    mov 40(%rbp), %rdx  /* C */
    mov 48(%rbp), %rsi  /* D */
    mov 56(%rbp), %rdi  /* G */
    
    /* Save pointers on stack for easy access */
    mov %rax, -8(%rbp)  /* A */
    mov %rcx, -16(%rbp) /* B (will use from memory) */
    mov %rdx, -24(%rbp) /* C */
    mov %rsi, -32(%rbp) /* D */
    mov %rdi, -40(%rbp) /* G */
    
    /* Phase 1: Compute E = A * B (ni x nk * nk x nj -> ni x nj) */
    xor %r8, %r8        /* i = 0 */
.loop_e_i:
    cmp %r12, %r8
    jge .phase2
    
    xor %r9, %r9        /* j = 0 */
.loop_e_j:
    cmp %r13, %r9
    jge .phase1_next_i
    
    /* Compute E[i][j] = sum_k A[i][k] * B[k][j] */
    movsd $0.0, %xmm0
    cvtsi2sd %xmm0, %xmm0  /* xmm0 = 0.0 */
    xor %rcx, %rcx      /* k = 0 */
    
.loop_e_k:
    cmp %r14, %rcx
    jge .end_e_k
    
    /* A[i][k] is at A + i*nk + k */
    mov %r8, %rax
    imul %r14, %rax
    add %rcx, %rax
    mov -8(%rbp), %rdx  /* A pointer */
    movsd (%rdx,%rax,8), %xmm1
    
    /* B[k][j] is at B + k*nj + j */
    mov %rcx, %rax
    imul %r13, %rax
    add %r9, %rax
    mov -16(%rbp), %rdx /* B pointer */
    movsd (%rdx,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop_e_k
    
.end_e_k:
    /* E[i][j] = xmm0 */
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm0, (%r10,%rax,8)
    
    inc %r9
    jmp .loop_e_j
    
.phase1_next_i:
    inc %r8
    jmp .loop_e_i
    
    /* Phase 2: Compute F = C * D (nj x nm * nm x nl -> nj x nl) */
.phase2:
    xor %r8, %r8        /* i = 0 */
.loop_f_i:
    cmp %r13, %r8
    jge .phase3
    
    xor %r9, %r9        /* j = 0 */
.loop_f_j:
    cmp %r15, %r9
    jge .phase2_next_i
    
    /* Compute F[i][j] = sum_k C[i][k] * D[k][j] */
    movsd $0.0, %xmm0
    cvtsi2sd %xmm0, %xmm0
    xor %rcx, %rcx      /* k = 0 */
    
.loop_f_k:
    cmp %rbx, %rcx
    jge .end_f_k
    
    /* C[i][k] is at C + i*nm + k */
    mov %r8, %rax
    imul %rbx, %rax
    add %rcx, %rax
    mov -24(%rbp), %rdx /* C pointer */
    movsd (%rdx,%rax,8), %xmm1
    
    /* D[k][j] is at D + k*nl + j */
    mov %rcx, %rax
    imul %r15, %rax
    add %r9, %rax
    mov -32(%rbp), %rdx /* D pointer */
    movsd (%rdx,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop_f_k
    
.end_f_k:
    /* F[i][j] = xmm0 */
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    movsd %xmm0, (%r11,%rax,8)
    
    inc %r9
    jmp .loop_f_j
    
.phase2_next_i:
    inc %r8
    jmp .loop_f_i
    
    /* Phase 3: Compute G = E * F (ni x nj * nj x nl -> ni x nl) */
.phase3:
    xor %r8, %r8        /* i = 0 */
.loop_g_i:
    cmp %r12, %r8
    jge .done
    
    xor %r9, %r9        /* j = 0 */
.loop_g_j:
    cmp %r15, %r9
    jge .phase3_next_i
    
    /* Compute G[i][j] = sum_k E[i][k] * F[k][j] */
    movsd $0.0, %xmm0
    cvtsi2sd %xmm0, %xmm0
    xor %rcx, %rcx      /* k = 0 */
    
.loop_g_k:
    cmp %r13, %rcx
    jge .end_g_k
    
    /* E[i][k] is at E + i*nj + k */
    mov %r8, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd (%r10,%rax,8), %xmm1
    
    /* F[k][j] is at F + k*nl + j */
    mov %rcx, %rax
    imul %r15, %rax
    add %r9, %rax
    movsd (%r11,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop_g_k
    
.end_g_k:
    /* G[i][j] = xmm0 */
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    mov -40(%rbp), %rdx /* G pointer */
    movsd %xmm0, (%rdx,%rax,8)
    
    inc %r9
    jmp .loop_g_j
    
.phase3_next_i:
    inc %r8
    jmp .loop_g_i
    
.done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
