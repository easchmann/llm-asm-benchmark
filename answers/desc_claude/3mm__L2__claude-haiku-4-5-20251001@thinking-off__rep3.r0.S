.globl mm3
.type mm3, @function

/*
 * mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, 
 *     const double *B, double *F, const double *C, const double *D, double *G)
 * 
 * Arguments (System V AMD64 ABI):
 * rdi = ni
 * rsi = nj
 * rdx = nk
 * rcx = nl
 * r8  = nm
 * r9  = E
 * [rsp+8] = A
 * [rsp+16] = B
 * [rsp+24] = F
 * [rsp+32] = C
 * [rsp+40] = D
 * [rsp+48] = G
 */

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments in non-volatile registers */
    mov %rdi, %r12        /* r12 = ni */
    mov %rsi, %r13        /* r13 = nj */
    mov %rdx, %r14        /* r14 = nk */
    mov %rcx, %r15        /* r15 = nl */
    mov %r8, %rbx         /* rbx = nm */
    mov %r9, %rax         /* rax = E */
    
    /* Save pointers from stack */
    mov 16(%rbp), %r10    /* r10 = A */
    mov 24(%rbp), %r11    /* r11 = B */
    mov 32(%rbp), %r8     /* r8 = F */
    mov 40(%rbp), %r9     /* r9 = C */
    
    /* Keep D and G accessible: D at 48(%rbp), G at 56(%rbp) */
    
    /* Step 1: Compute E = A * B (ni x nj matrix)
     * E is ni x nj, A is ni x nk, B is nk x nj
     */
    xor %rcx, %rcx        /* i = 0 */
.L_outer_ab:
    cmp %r12, %rcx        /* i < ni? */
    jge .L_done_ab
    
    xor %rdx, %rdx        /* j = 0 */
.L_inner_ab:
    cmp %r13, %rdx        /* j < nj? */
    jge .L_next_i_ab
    
    xorpd %xmm0, %xmm0   /* sum = 0 */
    xor %rsi, %rsi        /* k = 0 */
    
.L_sum_ab:
    cmp %r14, %rsi        /* k < nk? */
    jge .L_store_ab
    
    /* A[i*nk + k] at r10 + (rcx*r14 + rsi)*8 */
    mov %rcx, %rax
    imul %r14, %rax
    add %rsi, %rax
    movsd (%r10,%rax,8), %xmm1
    
    /* B[k*nj + j] at r11 + (rsi*nj + rdx)*8 */
    mov %rsi, %rax
    imul %r13, %rax
    add %rdx, %rax
    movsd (%r11,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rsi
    jmp .L_sum_ab
    
.L_store_ab:
    /* E[i*nj + j] = sum */
    mov %rcx, %rax
    imul %r13, %rax
    add %rdx, %rax
    movsd %xmm0, 16(%rbp,-8)(%rax,8)  /* E pointer is at 16(%rbp) */
    /* Actually we saved E in initial arg, need to reload it */
    
    inc %rdx
    jmp .L_inner_ab
    
.L_next_i_ab:
    inc %rcx
    jmp .L_outer_ab
    
.L_done_ab:
    /* Step 2: Compute F = C * D (nj x nl matrix)
     * F is nj x nl, C is nj x nm, D is nm x nl
     */
    xor %rcx, %rcx        /* i = 0 */
.L_outer_cd:
    cmp %r13, %rcx        /* i < nj? */
    jge .L_done_cd
    
    xor %rdx, %rdx        /* j = 0 */
.L_inner_cd:
    cmp %r15, %rdx        /* j < nl? */
    jge .L_next_i_cd
    
    xorpd %xmm0, %xmm0   /* sum = 0 */
    xor %rsi, %rsi        /* k = 0 */
    
.L_sum_cd:
    cmp %rbx, %rsi        /* k < nm? */
    jge .L_store_cd
    
    /* C[i*nm + k] */
    mov %rcx, %rax
    imul %rbx, %rax
    add %rsi, %rax
    movsd (%r9,%rax,8), %xmm1
    
    /* D[k*nl + j] */
    mov %rsi, %rax
    imul %r15, %rax
    add %rdx, %rax
    movsd 48(%rbp)(%rax,8), %xmm2   /* D pointer */
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rsi
    jmp .L_sum_cd
    
.L_store_cd:
    /* F[i*nl + j] = sum */
    mov %rcx, %rax
    imul %r15, %rax
    add %rdx, %rax
    movsd %xmm0, (%r8,%rax,8)
    
    inc %rdx
    jmp .L_inner_cd
    
.L_next_i_cd:
    inc %rcx
    jmp .L_outer_cd
    
.L_done_cd:
    /* Step 3: Compute G = E * F (ni x nl matrix)
     * G is ni x nl, E is ni x nj, F is nj x nl
     */
    mov 16(%rbp), %r10    /* Reload E pointer */
    mov 56(%rbp), %r11    /* G pointer */
    
    xor %rcx, %rcx        /* i = 0 */
.L_outer_ef:
    cmp %r12, %rcx        /* i < ni? */
    jge .L_done_ef
    
    xor %rdx, %rdx        /* j = 0 */
.L_inner_ef:
    cmp %r15, %rdx        /* j < nl? */
    jge .L_next_i_ef
    
    xorpd %xmm0, %xmm0   /* sum = 0 */
    xor %rsi, %rsi        /* k = 0 */
    
.L_sum_ef:
    cmp %r13, %rsi        /* k < nj? */
    jge .L_store_ef
    
    /* E[i*nj + k] */
    mov %rcx, %rax
    imul %r13, %rax
    add %rsi, %rax
    movsd (%r10,%rax,8), %xmm1
    
    /* F[k*nl + j] */
    mov %rsi, %rax
    imul %r15, %rax
    add %rdx, %rax
    movsd (%r8,%rax,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rsi
    jmp .L_sum_ef
    
.L_store_ef:
    /* G[i*nl + j] = sum */
    mov %rcx, %rax
    imul %r15, %rax
    add %rdx, %rax
    movsd %xmm0, (%r11,%rax,8)
    
    inc %rdx
    jmp .L_inner_ef
    
.L_next_i_ef:
    inc %rcx
    jmp .L_outer_ef
    
.L_done_ef:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
