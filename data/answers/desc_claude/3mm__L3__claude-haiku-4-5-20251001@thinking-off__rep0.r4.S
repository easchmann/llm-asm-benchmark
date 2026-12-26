.globl mm3

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
 * 
 * rdi = ni
 * rsi = nj
 * rdx = nk
 * rcx = nl
 * r8  = nm
 * r9  = E
 * [rsp+8]   = A
 * [rsp+16]  = B
 * [rsp+24]  = F
 * [rsp+32]  = C
 * [rsp+40]  = D
 * [rsp+48]  = G
 */

mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    /* Save parameters in callee-saved registers */
    mov     %rdi, %r12          /* ni */
    mov     %rsi, %r13          /* nj */
    mov     %rdx, %r14          /* nk */
    mov     %rcx, %r15          /* nl */
    mov     %r8, %rbx           /* nm */
    mov     %r9, %r10           /* E pointer */
    
    /* Save stack args to stack space */
    sub     $48, %rsp
    mov     16(%rbp), %rax      /* A */
    mov     %rax, 0(%rsp)       /* save A */
    mov     24(%rbp), %rax      /* B */
    mov     %rax, 8(%rsp)       /* save B */
    mov     32(%rbp), %rax      /* F */
    mov     %rax, 16(%rsp)      /* save F */
    mov     40(%rbp), %rax      /* C */
    mov     %rax, 24(%rsp)      /* save C */
    mov     48(%rbp), %rax      /* D */
    mov     %rax, 32(%rsp)      /* save D */
    mov     56(%rbp), %rax      /* G */
    mov     %rax, 40(%rsp)      /* save G */
    
    /* First: compute E = A * B */
    xor     %rax, %rax          /* i = 0 */
.L_ab_i_loop:
    cmp     %r12, %rax
    jge     .L_ab_done
    
    xor     %rcx, %rcx          /* j = 0 */
.L_ab_j_loop:
    cmp     %r13, %rcx
    jge     .L_ab_i_next
    
    /* Compute E[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j] */
    xorpd   %xmm0, %xmm0
    xor     %rdx, %rdx          /* k = 0 */
    
.L_ab_k_loop:
    cmp     %r14, %rdx
    jge     .L_ab_k_done
    
    /* A[i*nk + k] */
    mov     %rax, %r8
    imul    %r14, %r8
    add     %rdx, %r8
    mov     0(%rsp), %r9        /* A pointer */
    movsd   (%r9, %r8, 8), %xmm1
    
    /* B[k*nj + j] */
    mov     %rdx, %r8
    imul    %r13, %r8
    add     %rcx, %r8
    mov     8(%rsp), %r9        /* B pointer */
    movsd   (%r9, %r8, 8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %rdx
    jmp     .L_ab_k_loop
    
.L_ab_k_done:
    /* Store E[i*nj + j] */
    mov     %rax, %r8
    imul    %r13, %r8
    add     %rcx, %r8
    movsd   %xmm0, (%r10, %r8, 8)  /* E pointer in r10 */
    
    inc     %rcx
    jmp     .L_ab_j_loop
    
.L_ab_i_next:
    inc     %rax
    jmp     .L_ab_i_loop
    
.L_ab_done:
    
    /* Second: compute F = C * D */
    xor     %rax, %rax          /* i = 0 (nj loop) */
.L_cd_i_loop:
    cmp     %r13, %rax
    jge     .L_cd_done
    
    xor     %rcx, %rcx          /* j = 0 (nl loop) */
.L_cd_j_loop:
    cmp     %r15, %rcx
    jge     .L_cd_i_next
    
    /* Compute F[i*nl + j] = sum_k C[i*nm + k] * D[k*nl + j] */
    xorpd   %xmm0, %xmm0
    xor     %rdx, %rdx          /* k = 0 */
    
.L_cd_k_loop:
    cmp     %rbx, %rdx          /* nm */
    jge     .L_cd_k_done
    
    /* C[i*nm + k] */
    mov     %rax, %r8
    imul    %rbx, %r8
    add     %rdx, %r8
    mov     24(%rsp), %r9       /* C pointer */
    movsd   (%r9, %r8, 8), %xmm1
    
    /* D[k*nl + j] */
    mov     %rdx, %r8
    imul    %r15, %r8
    add     %rcx, %r8
    mov     32(%rsp), %r9       /* D pointer */
    movsd   (%r9, %r8, 8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %rdx
    jmp     .L_cd_k_loop
    
.L_cd_k_done:
    /* Store F[i*nl + j] */
    mov     %rax, %r8
    imul    %r15, %r8
    add     %rcx, %r8
    mov     16(%rsp), %r9       /* F pointer */
    movsd   %xmm0, (%r9, %r8, 8)
    
    inc     %rcx
    jmp     .L_cd_j_loop
    
.L_cd_i_next:
    inc     %rax
    jmp     .L_cd_i_loop
    
.L_cd_done:
    
    /* Third: compute G = E * F */
    xor     %rax, %rax          /* i = 0 (ni loop) */
.L_ef_i_loop:
    cmp     %r12, %rax
    jge     .L_ef_done
    
    xor     %rcx, %rcx          /* j = 0 (nl loop) */
.L_ef_j_loop:
    cmp     %r15, %rcx
    jge     .L_ef_i_next
    
    /* Compute G[i*nl + j] = sum_k E[i*nj + k] * F[k*nl + j] */
    xorpd   %xmm0, %xmm0
    xor     %rdx, %rdx          /* k = 0 */
    
.L_ef_k_loop:
    cmp     %r13, %rdx          /* nj */
    jge     .L_ef_k_done
    
    /* E[i*nj + k] */
    mov     %rax, %r8
    imul    %r13, %r8
    add     %rdx, %r8
    mov     %r10, %r9           /* E pointer */
    movsd   (%r9, %r8, 8), %xmm1
    
    /* F[k*nl + j] */
    mov     %rdx, %r8
    imul    %r15, %r8
    add     %rcx, %r8
    mov     16(%rsp), %r9       /* F pointer */
    movsd   (%r9, %r8, 8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %rdx
    jmp     .L_ef_k_loop
    
.L_ef_k_done:
    /* Store G[i*nl + j] */
    mov     %rax, %r8
    imul    %r15, %r8
    add     %rcx, %r8
    mov     40(%rsp), %r9       /* G pointer */
    movsd   %xmm0, (%r9, %r8, 8)
    
    inc     %rcx
    jmp     .L_ef_j_loop
    
.L_ef_i_next:
    inc     %rax
    jmp     .L_ef_i_loop
    
.L_ef_done:
    
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
