/* mm3.S - x86-64 assembly implementation of matrix triple product */
    .text
    .globl mm3

mm3:
    /* Prologue */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* Allocate local storage for pointers (E, A, B, F, C, D, G) */
    sub     $56, %rsp

    /* Save sizes into callee-saved registers */
    mov     %rdi, %r12              /* ni */
    mov     %rsi, %r13              /* nj */
    mov     %rdx, %r14              /* nk */
    mov     %rcx, %r15              /* nl */
    mov     %r8,  %rbx              /* nm */

    /* Store pointers to local slots */
    mov     %r9, -8(%rbp)           /* E */
    mov     16(%rbp), %rax
    mov     %rax, -16(%rbp)         /* A */
    mov     24(%rbp), %rax
    mov     %rax, -24(%rbp)         /* B */
    mov     32(%rbp), %rax
    mov     %rax, -32(%rbp)         /* F */
    mov     40(%rbp), %rax
    mov     %rax, -40(%rbp)         /* C */
    mov     48(%rbp), %rax
    mov     %rax, -48(%rbp)         /* D */
    mov     56(%rbp), %rax
    mov     %rax, -56(%rbp)         /* G */

    /* ----------------------------- E = A * B ----------------------------- */
    mov     -16(%rbp), %rsi         /* A */
    mov     -24(%rbp), %rdi         /* B */
    mov     -8(%rbp),  %r9          /* E */

    xor     %rdx, %rdx              /* i = 0 */
.L_E_i:
    cmp     %r12, %rdx              /* i < ni? */
    jge     .L_E_done

    /* compute A_row = A + i*nk */
    mov     %rsi, %r10
    mov     %rdx, %rax
    imul    %r14, %rax              /* i*nk */
    shl     $3, %rax
    add     %rax, %r10

    /* compute E_row = E + i*nj */
    mov     %r9, %r11
    mov     %rdx, %rax
    imul    %r13, %rax              /* i*nj */
    shl     $3, %rax
    add     %rax, %r11

    xor     %rcx, %rcx              /* j = 0 */
.L_E_j:
    cmp     %r13, %rcx              /* j < nj? */
    jge     .L_E_j_done

    xorpd   %xmm0, %xmm0            /* sum = 0 */
    xor     %rax, %rax              /* k = 0 */
.L_E_k:
    cmp     %r14, %rax              /* k < nk? */
    jge     .L_E_k_done

    movsd   (%r10,%rax,8), %xmm1    /* A[i*nk+k] */
    /* B[k*nj+j] = B + (k*nj+j)*8 */
    mov     %rax, %r8
    imul    %r13, %r8               /* k*nj */
    shl     $3, %r8
    add     %rdi, %r8               /* + B */
    lea     (%r8,%rcx,8), %r8       /* + j*8 */
    mulsd   (%r8), %xmm1
    addsd   %xmm1, %xmm0

    inc     %rax
    jmp     .L_E_k
.L_E_k_done:
    movsd   %xmm0, (%r11,%rcx,8)    /* E[i*nj+j] = sum */
    inc     %rcx
    jmp     .L_E_j
.L_E_j_done:
    inc     %rdx
    jmp     .L_E_i
.L_E_done:

    /* ----------------------------- F = C * D ----------------------------- */
    mov     -40(%rbp), %rsi         /* C */
    mov     -48(%rbp), %rdi         /* D */
    mov     -32(%rbp), %r9          /* F */

    xor     %rdx, %rdx              /* i = 0 */
.L_F_i:
    cmp     %r13, %rdx              /* i < nj? */
    jge     .L_F_done

    /* C_row = C + i*nm */
    mov     %rsi, %r10
    mov     %rdx, %rax
    imul    %rbx, %rax              /* i*nm */
    shl     $3, %rax
    add     %rax, %r10

    /* F_row = F + i*nl */
    mov     %r9, %r11
    mov     %rdx, %rax
    imul    %r15, %rax              /* i*nl */
    shl     $3, %rax
    add     %rax, %r11

    xor     %rcx, %rcx              /* j = 0 */
.L_F_j:
    cmp     %r15, %rcx              /* j < nl? */
    jge     .L_F_j_done

    xorpd   %xmm0, %xmm0
    xor     %rax, %rax              /* k = 0 */
.L_F_k:
    cmp     %rbx, %rax              /* k < nm? */
    jge     .L_F_k_done

    movsd   (%r10,%rax,8), %xmm1    /* C[i*nm+k] */
    /* D[k*nl+j] = D + (k*nl+j)*8 */
    mov     %rax, %r8
    imul    %r15, %r8               /* k*nl */
    shl     $3, %r8
    add     %rdi, %r8               /* + D */
    lea     (%r8,%rcx,8), %r8
    mulsd   (%r8), %xmm1
    addsd   %xmm1, %xmm0

    inc     %rax
    jmp     .L_F_k
.L_F_k_done:
    movsd   %xmm0, (%r11,%rcx,8)    /* F[i*nl+j] = sum */
    inc     %rcx
    jmp     .L_F_j
.L_F_j_done:
    inc     %rdx
    jmp     .L_F_i
.L_F_done:

    /* ----------------------------- G = E * F ----------------------------- */
    mov     -8(%rbp),  %rsi         /* E */
    mov     -32(%rbp), %rdi         /* F */
    mov     -56(%rbp), %r9          /* G */

    xor     %rdx, %rdx              /* i = 0 */
.L_G_i:
    cmp     %r12, %rdx              /* i < ni? */
    jge     .L_G_done

    /* E_row = E + i*nj */
    mov     %rsi, %r10
    mov     %rdx, %rax
    imul    %r13, %rax              /* i*nj */
    shl     $3, %rax
    add     %rax, %r10

    /* G_row = G + i*nl */
    mov     %r9, %r11
    mov     %rdx, %rax
    imul    %r15, %rax              /* i*nl */
    shl     $3, %rax
    add     %rax, %r11

    xor     %rcx, %rcx              /* j = 0 */
.L_G_j:
    cmp     %r15, %rcx              /* j < nl? */
    jge     .L_G_j_done

    xorpd   %xmm0, %xmm0
    xor     %rax, %rax              /* k = 0 */
.L_G_k:
    cmp     %r13, %rax              /* k < nj? */
    jge     .L_G_k_done

    movsd   (%r10,%rax,8), %xmm1    /* E[i*nj+k] */
    /* F[k*nl+j] = F + (k*nl+j)*8 */
    mov     %rax, %r8
    imul    %r15, %r8               /* k*nl */
    shl     $3, %r8
    add     %rdi, %r8               /* + F */
    lea     (%r8,%rcx,8), %r8
    mulsd   (%r8), %xmm1
    addsd   %xmm1, %xmm0

    inc     %rax
    jmp     .L_G_k
.L_G_k_done:
    movsd   %xmm0, (%r11,%rcx,8)    /* G[i*nl+j] = sum */
    inc     %rcx
    jmp     .L_G_j
.L_G_j_done:
    inc     %rdx
    jmp     .L_G_i
.L_G_done:

    /* Epilogue */
    add     $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
