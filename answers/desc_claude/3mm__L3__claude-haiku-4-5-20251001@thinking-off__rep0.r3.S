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
    
    /* Save parameters in callee-saved registers for later */
    mov     %rdi, %r12          /* ni */
    mov     %rsi, %r13          /* nj */
    mov     %rdx, %r14          /* nk */
    mov     %rcx, %r15          /* nl */
    
    /* Stack after pushes: rsp points to old r15, so offsets from rbp are:
       rbp+8 = return address
       rbp+16 = A
       rbp+24 = B
       rbp+32 = F
       rbp+40 = C
       rbp+48 = D
       rbp+56 = G
    */
    
    mov     %r8, %rbx           /* nm */
    mov     %r9, %r10           /* E pointer */
    
    mov     16(%rbp), %rax      /* A pointer */
    mov     24(%rbp), %rcx      /* B pointer */
    mov     32(%rbp), %r8       /* F pointer */
    mov     40(%rbp), %r9       /* C pointer */
    mov     48(%rbp), %r10_save  /* D pointer - need to save */
    mov     56(%rbp), %r11      /* G pointer */
    
    /* Save these in more registers since we're running out */
    mov     %r9, %r10           /* C pointer in r10 */
    mov     48(%rbp), %r9       /* D pointer in r9 */
    mov     %rax, %r10_temp     /* Need different approach */
    
    /* Let me use stack for temporaries instead */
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
    xor     %r0, %r0            /* i = 0 */
.L_ab_i_loop:
    cmp     %r12, %r0
    jge     .L_ab_done
    
    xor     %r1, %r1            /* j = 0 */
.L_ab_j_loop:
    cmp     %r13, %r1
    jge     .L_ab_i_next
    
    /* Compute E[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j] */
    xorpd   %xmm0, %xmm0
    xor     %r2, %r2            /* k = 0 */
    
.L_ab_k_loop:
    cmp     %r14, %r2
    jge     .L_ab_k_done
    
    /* A[i*nk + k] */
    mov     %r0, %rax
    imul    %r14, %rax
    add     %r2, %rax
    mov     0(%rsp), %rcx       /* A pointer */
    movsd   (%rcx, %rax, 8), %xmm1
    
    /* B[k*nj + j] */
    mov     %r2, %rax
    imul    %r13, %rax
    add     %r1, %rax
    mov     8(%rsp), %rcx       /* B pointer */
    movsd   (%rcx, %rax, 8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %r2
    jmp     .L_ab_k_loop
    
.L_ab_k_done:
    /* Store E[i*nj + j] */
    mov     %r0, %rax
    imul    %r13, %rax
    add     %r1, %rax
    movsd   %xmm0, (%r9, %rax, 8)  /* E in original r9 param */
    
    inc     %r1
    jmp     .L_ab_j_loop
    
.L_ab_i_next:
    inc     %r0
    jmp     .L_ab_i_loop
    
.L_ab_done:
    
    /* Second: compute F = C * D */
    xor     %r0, %r0            /* i = 0 (nj loop) */
.L_cd_i_loop:
    cmp     %r13, %r0
    jge     .L_cd_done
    
    xor     %r1, %r1            /* j = 0 (nl loop) */
.L_cd_j_loop:
    cmp     %r15, %r1
    jge     .L_cd_i_next
    
    /* Compute F[i*nl + j] = sum_k C[i*nm + k] * D[k*nl + j] */
    xorpd   %xmm0, %xmm0
    xor     %r2, %r2            /* k = 0 */
    
.L_cd_k_loop:
    cmp     %rbx, %r2           /* nm */
    jge     .L_cd_k_done
    
    /* C[i*nm + k] */
    mov     %r0, %rax
    imul    %rbx, %rax
    add     %r2, %rax
    mov     24(%rsp), %rcx      /* C pointer */
    movsd   (%rcx, %rax, 8), %xmm1
    
    /* D[k*nl + j] */
    mov     %r2, %rax
    imul    %r15, %rax
    add     %r1, %rax
    mov     32(%rsp), %rcx      /* D pointer */
    movsd   (%rcx, %rax, 8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %r2
    jmp     .L_cd_k_loop
    
.L_cd_k_done:
    /* Store F[i*nl + j] */
    mov     %r0, %rax
    imul    %r15, %rax
    add     %r1, %rax
    mov     16(%rsp), %rcx      /* F pointer */
    movsd   %xmm0, (%rcx, %rax, 8)
    
    inc     %r1
    jmp     .L_cd_j_loop
    
.L_cd_i_next:
    inc     %r0
    jmp     .L_cd_i_loop
    
.L_cd_done:
    
    /* Third: compute G = E * F */
    xor     %r0, %r0            /* i = 0 (ni loop) */
.L_ef_i_loop:
    cmp     %r12, %r0
    jge     .L_ef_done
    
    xor     %r1, %r1            /* j = 0 (nl loop) */
.L_ef_j_loop:
    cmp     %r15, %r1
    jge     .L_ef_i_next
    
    /* Compute G[i*nl + j] = sum_k E[i*nj + k] * F[k*nl + j] */
    xorpd   %xmm0, %xmm0
    xor     %r2, %r2            /* k = 0 */
    
.L_ef_k_loop:
    cmp     %r13, %r2           /* nj */
    jge     .L_ef_k_done
    
    /* E[i*nj + k] */
    mov     %r0, %rax
    imul    %r13, %rax
    add     %r2, %rax
    mov     %r9, %rcx           /* E pointer (original r9) */
    movsd   (%rcx, %rax, 8), %xmm1
    
    /* F[k*nl + j] */
    mov     %r2, %rax
    imul    %r15, %rax
    add     %r1, %rax
    mov     16(%rsp), %rcx      /* F pointer */
    movsd   (%rcx, %rax, 8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %r2
    jmp     .L_ef_k_loop
    
.L_ef_k_done:
    /* Store G[i*nl + j] */
    mov     %r0, %rax
    imul    %r15, %rax
    add     %r1, %rax
    mov     40(%rsp), %rcx      /* G pointer */
    movsd   %xmm0, (%rcx, %rax, 8)
    
    inc     %r1
    jmp     .L_ef_j_loop
    
.L_ef_i_next:
    inc     %r0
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
