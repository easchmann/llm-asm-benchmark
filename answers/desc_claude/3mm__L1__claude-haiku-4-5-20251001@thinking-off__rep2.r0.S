.globl mm3
.type mm3, @function

/* 
 * mm3(long ni, long nj, long nk, long nl, long nm, 
 *     double *E, const double *A, const double *B, 
 *     double *F, const double *C, const double *D, double *G)
 *
 * Arguments (System V AMD64 ABI):
 * rdi = ni
 * rsi = nj
 * rdx = nk
 * rcx = nl
 * r8  = nm
 * r9  = E
 * [rsp + 8]  = A
 * [rsp + 16] = B
 * [rsp + 24] = F
 * [rsp + 32] = C
 * [rsp + 40] = D
 * [rsp + 48] = G
 */

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    /* Save arguments in registers for later use */
    mov %rdi, %r12       /* ni */
    mov %rsi, %r13       /* nj */
    mov %rdx, %r14       /* nk */
    mov %rcx, %r15       /* nl */
    mov %r8, %rbx        /* nm */
    mov %r9, %r8         /* E */
    mov 8(%rbp), %r9     /* A */
    mov 16(%rbp), %r10   /* B */
    mov 24(%rbp), %r11   /* F */
    mov 32(%rbp), %r10   /* oops, reuse r10 as temp */
    
    /* Reload from stack properly */
    mov 8(%rbp), %r9     /* A */
    
    /* First phase: compute E = A * B (ni x nj matrix) */
    xor %rax, %rax       /* i = 0 */
.L_E_loop_i:
    cmp %r12, %rax
    jge .L_E_done
    
    xor %rcx, %rcx       /* j = 0 */
.L_E_loop_j:
    cmp %r13, %rcx
    jge .L_E_next_i
    
    /* E[i][j] = sum_k A[i][k] * B[k][j] */
    xorpd %xmm0, %xmm0   /* accumulator */
    xor %rdx, %rdx       /* k = 0 */
.L_E_inner:
    cmp %r14, %rdx
    jge .L_E_inner_done
    
    /* A[i][k] at address r9 + (i * nk + k) * 8 */
    mov %rax, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    shl $3, %rsi
    movsd (%r9,%rsi,1), %xmm1
    
    /* B[k][j] at address r10 + (k * nj + j) * 8 */
    mov %rdx, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    
    mov 16(%rbp), %r10   /* reload B */
    movsd (%r10,%rsi,1), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_E_inner
    
.L_E_inner_done:
    /* Store E[i][j] = E + (i * nj + j) * 8 */
    mov %rax, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    movsd %xmm0, (%r8,%rsi,1)
    
    inc %rcx
    jmp .L_E_loop_j
    
.L_E_next_i:
    inc %rax
    jmp .L_E_loop_i
    
.L_E_done:
    
    /* Second phase: compute F = C * D (nj x nl matrix) */
    xor %rax, %rax       /* i = 0 */
.L_F_loop_i:
    cmp %r13, %rax
    jge .L_F_done
    
    xor %rcx, %rcx       /* j = 0 */
.L_F_loop_j:
    cmp %r15, %rcx
    jge .L_F_next_i
    
    /* F[i][j] = sum_k C[i][k] * D[k][j] */
    xorpd %xmm0, %xmm0   /* accumulator */
    xor %rdx, %rdx       /* k = 0 */
.L_F_inner:
    cmp %rbx, %rdx       /* compare with nm */
    jge .L_F_inner_done
    
    /* C[i][k] at address C + (i * nm + k) * 8 */
    mov %rax, %rsi
    imul %rbx, %rsi
    add %rdx, %rsi
    shl $3, %rsi
    
    mov 32(%rbp), %r10   /* C */
    movsd (%r10,%rsi,1), %xmm1
    
    /* D[k][j] at address D + (k * nl + j) * 8 */
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    
    mov 40(%rbp), %r10   /* D */
    movsd (%r10,%rsi,1), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_F_inner
    
.L_F_inner_done:
    /* Store F[i][j] = F + (i * nl + j) * 8 */
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    
    mov 24(%rbp), %r10   /* F */
    movsd %xmm0, (%r10,%rsi,1)
    
    inc %rcx
    jmp .L_F_loop_j
    
.L_F_next_i:
    inc %rax
    jmp .L_F_loop_i
    
.L_F_done:
    
    /* Third phase: compute G = E * F (ni x nl matrix) */
    xor %rax, %rax       /* i = 0 */
.L_G_loop_i:
    cmp %r12, %rax
    jge .L_G_done
    
    xor %rcx, %rcx       /* j = 0 */
.L_G_loop_j:
    cmp %r15, %rcx
    jge .L_G_next_i
    
    /* G[i][j] = sum_k E[i][k] * F[k][j] */
    xorpd %xmm0, %xmm0   /* accumulator */
    xor %rdx, %rdx       /* k = 0 */
.L_G_inner:
    cmp %r13, %rdx       /* compare with nj */
    jge .L_G_inner_done
    
    /* E[i][k] at address E + (i * nj + k) * 8 */
    mov %rax, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    shl $3, %rsi
    movsd (%r8,%rsi,1), %xmm1
    
    /* F[k][j] at address F + (k * nl + j) * 8 */
    mov %rdx, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    
    mov 24(%rbp), %r10   /* F */
    movsd (%r10,%rsi,1), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_G_inner
    
.L_G_inner_done:
    /* Store G[i][j] = G + (i * nl + j) * 8 */
    mov %rax, %rsi
    imul %r15, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    
    mov 48(%rbp), %r10   /* G */
    movsd %xmm0, (%r10,%rsi,1)
    
    inc %rcx
    jmp .L_G_loop_j
    
.L_G_next_i:
    inc %rax
    jmp .L_G_loop_i
    
.L_G_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
