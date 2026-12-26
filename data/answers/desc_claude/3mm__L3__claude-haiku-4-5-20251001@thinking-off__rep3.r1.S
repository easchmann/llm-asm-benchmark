/* x86-64 assembly implementation of mm3 function
 * void mm3(long ni, long nj, long nk, long nl, long nm, 
 *          double *E, const double *A, const double *B, 
 *          double *F, const double *C, const double *D, double *G)
 * 
 * Arguments (System V calling convention):
 * rdi = ni
 * rsi = nj
 * rdx = nk
 * rcx = nl
 * r8  = nm
 * r9  = E
 * [rsp+8]  = A
 * [rsp+16] = B
 * [rsp+24] = F
 * [rsp+32] = C
 * [rsp+40] = D
 * [rsp+48] = G
 */

.globl mm3
.type mm3, @function

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp
    
    /* Save arguments to stack for easy access */
    mov %rdi, -8(%rbp)    /* ni */
    mov %rsi, -16(%rbp)   /* nj */
    mov %rdx, -24(%rbp)   /* nk */
    mov %rcx, -32(%rbp)   /* nl */
    mov %r8, -40(%rbp)    /* nm */
    mov %r9, -48(%rbp)    /* E */
    
    mov 16(%rbp), %r10
    mov %r10, -56(%rbp)   /* A */
    mov 24(%rbp), %r10
    mov %r10, -64(%rbp)   /* B */
    mov 32(%rbp), %r10
    mov %r10, -72(%rbp)   /* F */
    mov 40(%rbp), %r10
    mov %r10, -80(%rbp)   /* C */
    mov 48(%rbp), %r10
    mov %r10, -88(%rbp)   /* D */
    mov 56(%rbp), %r10
    mov %r10, -96(%rbp)   /* G */
    
    /* Step 1: E = A * B (ni x nk * nk x nj = ni x nj) */
    mov -8(%rbp), %r12    /* r12 = ni */
    mov -16(%rbp), %r13   /* r13 = nj */
    mov -24(%rbp), %r14   /* r14 = nk */
    
    xor %r15, %r15        /* r15 = i counter */
    
.loop_e_i:
    cmp %r12, %r15
    jge .end_e_i
    
    xor %rbx, %rbx        /* rbx = j counter */
    
.loop_e_j:
    cmp %r13, %rbx
    jge .end_e_j
    
    /* E[i*nj + j] = sum over k of A[i*nk + k] * B[k*nj + j] */
    pxor %xmm0, %xmm0     /* accumulator */
    xor %rcx, %rcx        /* k counter */
    
.loop_e_k:
    cmp %r14, %rcx
    jge .end_e_k
    
    /* Load A[i*nk + k] */
    mov -56(%rbp), %rax   /* A base */
    mov %r15, %rdx
    imul %r14, %rdx       /* i * nk */
    add %rcx, %rdx        /* + k */
    movsd (%rax,%rdx,8), %xmm1
    
    /* Load B[k*nj + j] */
    mov -64(%rbp), %rax   /* B base */
    mov %rcx, %rdx
    imul %r13, %rdx       /* k * nj */
    add %rbx, %rdx        /* + j */
    movsd (%rax,%rdx,8), %xmm2
    
    /* Multiply and accumulate */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop_e_k
    
.end_e_k:
    /* Store E[i*nj + j] */
    mov -48(%rbp), %rax   /* E base */
    mov %r15, %rdx
    imul %r13, %rdx       /* i * nj */
    add %rbx, %rdx        /* + j */
    movsd %xmm0, (%rax,%rdx,8)
    
    inc %rbx
    jmp .loop_e_j
    
.end_e_j:
    inc %r15
    jmp .loop_e_i
    
.end_e_i:
    
    /* Step 2: F = C * D (nj x nm * nm x nl = nj x nl) */
    mov -16(%rbp), %r12   /* r12 = nj */
    mov -40(%rbp), %r13   /* r13 = nm */
    mov -32(%rbp), %r14   /* r14 = nl */
    
    xor %r15, %r15        /* r15 = i counter */
    
.loop_f_i:
    cmp %r12, %r15
    jge .end_f_i
    
    xor %rbx, %rbx        /* rbx = j counter */
    
.loop_f_j:
    cmp %r14, %rbx
    jge .end_f_j
    
    /* F[i*nl + j] = sum over k of C[i*nm + k] * D[k*nl + j] */
    pxor %xmm0, %xmm0     /* accumulator */
    xor %rcx, %rcx        /* k counter */
    
.loop_f_k:
    cmp %r13, %rcx
    jge .end_f_k
    
    /* Load C[i*nm + k] */
    mov -80(%rbp), %rax   /* C base */
    mov %r15, %rdx
    imul %r13, %rdx       /* i * nm */
    add %rcx, %rdx        /* + k */
    movsd (%rax,%rdx,8), %xmm1
    
    /* Load D[k*nl + j] */
    mov -88(%rbp), %rax   /* D base */
    mov %rcx, %rdx
    imul %r14, %rdx       /* k * nl */
    add %rbx, %rdx        /* + j */
    movsd (%rax,%rdx,8), %xmm2
    
    /* Multiply and accumulate */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop_f_k
    
.end_f_k:
    /* Store F[i*nl + j] */
    mov -72(%rbp), %rax   /* F base */
    mov %r15, %rdx
    imul %r14, %rdx       /* i * nl */
    add %rbx, %rdx        /* + j */
    movsd %xmm0, (%rax,%rdx,8)
    
    inc %rbx
    jmp .loop_f_j
    
.end_f_j:
    inc %r15
    jmp .loop_f_i
    
.end_f_i:
    
    /* Step 3: G = E * F (ni x nj * nj x nl = ni x nl) */
    mov -8(%rbp), %r12    /* r12 = ni */
    mov -16(%rbp), %r13   /* r13 = nj */
    mov -32(%rbp), %r14   /* r14 = nl */
    
    xor %r15, %r15        /* r15 = i counter */
    
.loop_g_i:
    cmp %r12, %r15
    jge .end_g_i
    
    xor %rbx, %rbx        /* rbx = j counter */
    
.loop_g_j:
    cmp %r14, %rbx
    jge .end_g_j
    
    /* G[i*nl + j] = sum over k of E[i*nj + k] * F[k*nl + j] */
    pxor %xmm0, %xmm0     /* accumulator */
    xor %rcx, %rcx        /* k counter */
    
.loop_g_k:
    cmp %r13, %rcx
    jge .end_g_k
    
    /* Load E[i*nj + k] */
    mov -48(%rbp), %rax   /* E base */
    mov %r15, %rdx
    imul %r13, %rdx       /* i * nj */
    add %rcx, %rdx        /* + k */
    movsd (%rax,%rdx,8), %xmm1
    
    /* Load F[k*nl + j] */
    mov -72(%rbp), %rax   /* F base */
    mov %rcx, %rdx
    imul %r14, %rdx       /* k * nl */
    add %rbx, %rdx        /* + j */
    movsd (%rax,%rdx,8), %xmm2
    
    /* Multiply and accumulate */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .loop_g_k
    
.end_g_k:
    /* Store G[i*nl + j] */
    mov -96(%rbp), %rax   /* G base */
    mov %r15, %rdx
    imul %r14, %rdx       /* i * nl */
    add %rbx, %rdx        /* + j */
    movsd %xmm0, (%rax,%rdx,8)
    
    inc %rbx
    jmp .loop_g_j
    
.end_g_j:
    inc %r15
    jmp .loop_g_i
    
.end_g_i:
    
    /* Cleanup and return */
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret
