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
 *
 * Compute E = A * B  (ni x nk) * (nk x nj) = ni x nj
 * Compute F = C * D  (nj x nm) * (nm x nl) = nj x nl
 * Compute G = E * F  (ni x nj) * (nj x nl) = ni x nl
 */

mm3:
    push    %rbp
    mov     %rsp, %rbp
    sub     $80, %rsp           /* Allocate space for local variables */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    /* Save arguments on stack for later use */
    mov     %rdi, -8(%rbp)      /* ni */
    mov     %rsi, -16(%rbp)     /* nj */
    mov     %rdx, -24(%rbp)     /* nk */
    mov     %rcx, -32(%rbp)     /* nl */
    mov     %r8, -40(%rbp)      /* nm */
    mov     %r9, -48(%rbp)      /* E */
    
    /* After sub and 5 pushes, parameters are at different offsets */
    mov     16(%rbp), %r10      /* A */
    mov     24(%rbp), %r11      /* B */
    mov     32(%rbp), %r12      /* F */
    mov     40(%rbp), %r13      /* C */
    mov     48(%rbp), %r14      /* D */
    mov     56(%rbp), %r15      /* G */
    
    /* First: compute E = A * B */
    xor     %rbx, %rbx          /* i = 0 */
.L_ab_i_loop:
    cmp     %rdi, %rbx
    jge     .L_ab_done
    
    xor     %r8, %r8            /* j = 0 */
.L_ab_j_loop:
    cmp     %rsi, %r8
    jge     .L_ab_i_next
    
    /* Compute E[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j] */
    xorpd   %xmm0, %xmm0
    xor     %r9, %r9            /* k = 0 */
    
.L_ab_k_loop:
    cmp     %rdx, %r9
    jge     .L_ab_k_done
    
    /* Compute indices */
    mov     %rbx, %rax
    imul    %rdx, %rax
    add     %r9, %rax           /* A[i*nk + k] */
    
    mov     %r9, %rcx
    imul    %rsi, %rcx
    add     %r8, %rcx           /* B[k*nj + j] */
    
    movsd   (%r10, %rax, 8), %xmm1
    movsd   (%r11, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %r9
    jmp     .L_ab_k_loop
    
.L_ab_k_done:
    /* Store E[i*nj + j] */
    mov     %rbx, %rax
    imul    %rsi, %rax
    add     %r8, %rax
    mov     -48(%rbp), %rcx     /* E pointer */
    movsd   %xmm0, (%rcx, %rax, 8)
    
    inc     %r8
    jmp     .L_ab_j_loop
    
.L_ab_i_next:
    inc     %rbx
    jmp     .L_ab_i_loop
    
.L_ab_done:
    
    /* Second: compute F = C * D */
    xor     %rbx, %rbx          /* i = 0 (nj loop) */
.L_cd_i_loop:
    cmp     %rsi, %rbx
    jge     .L_cd_done
    
    xor     %r8, %r8            /* j = 0 (nl loop) */
.L_cd_j_loop:
    cmp     %rcx, %r8
    jge     .L_cd_i_next
    
    /* Compute F[i*nl + j] = sum_k C[i*nm + k] * D[k*nl + j] */
    xorpd   %xmm0, %xmm0
    xor     %r9, %r9            /* k = 0 */
    
.L_cd_k_loop:
    cmp     -40(%rbp), %r9      /* nm */
    jge     .L_cd_k_done
    
    /* Compute indices */
    mov     %rbx, %rax
    imul    -40(%rbp), %rax     /* nm */
    add     %r9, %rax           /* C[i*nm + k] */
    
    mov     %r9, %rdx
    imul    %rcx, %rdx          /* nl */
    add     %r8, %rdx           /* D[k*nl + j] */
    
    movsd   (%r13, %rax, 8), %xmm1
    movsd   (%r14, %rdx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %r9
    jmp     .L_cd_k_loop
    
.L_cd_k_done:
    /* Store F[i*nl + j] */
    mov     %rbx, %rax
    imul    %rcx, %rax
    add     %r8, %rax
    movsd   %xmm0, (%r12, %rax, 8)
    
    inc     %r8
    jmp     .L_cd_j_loop
    
.L_cd_i_next:
    inc     %rbx
    jmp     .L_cd_i_loop
    
.L_cd_done:
    
    /* Third: compute G = E * F */
    xor     %rbx, %rbx          /* i = 0 (ni loop) */
.L_ef_i_loop:
    cmp     -8(%rbp), %rbx      /* ni */
    jge     .L_ef_done
    
    xor     %r8, %r8            /* j = 0 (nl loop) */
.L_ef_j_loop:
    cmp     -32(%rbp), %r8      /* nl */
    jge     .L_ef_i_next
    
    /* Compute G[i*nl + j] = sum_k E[i*nj + k] * F[k*nl + j] */
    xorpd   %xmm0, %xmm0
    xor     %r9, %r9            /* k = 0 */
    
.L_ef_k_loop:
    cmp     -16(%rbp), %r9      /* nj */
    jge     .L_ef_k_done
    
    /* Compute indices */
    mov     %rbx, %rax
    imul    -16(%rbp), %rax     /* nj */
    add     %r9, %rax           /* E[i*nj + k] */
    
    mov     %r9, %rdx
    imul    -32(%rbp), %rdx     /* nl */
    add     %r8, %rdx           /* F[k*nl + j] */
    
    mov     -48(%rbp), %rcx     /* E pointer */
    movsd   (%rcx, %rax, 8), %xmm1
    movsd   (%r12, %rdx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %r9
    jmp     .L_ef_k_loop
    
.L_ef_k_done:
    /* Store G[i*nl + j] */
    mov     %rbx, %rax
    imul    -32(%rbp), %rax     /* nl */
    add     %r8, %rax
    movsd   %xmm0, (%r15, %rax, 8)
    
    inc     %r8
    jmp     .L_ef_j_loop
    
.L_ef_i_next:
    inc     %rbx
    jmp     .L_ef_i_loop
    
.L_ef_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    add     $80, %rsp
    pop     %rbp
    ret
