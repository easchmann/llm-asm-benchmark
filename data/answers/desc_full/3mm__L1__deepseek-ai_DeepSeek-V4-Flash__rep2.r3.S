        .text
        .globl  mm3
        .type   mm3, @function

mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $80, %rsp

        /* Save parameters */
        mov     %rdi, -8(%rbp)      /* ni */
        mov     %rsi, -16(%rbp)     /* nj */
        mov     %rdx, -24(%rbp)     /* nk */
        mov     %rcx, -32(%rbp)     /* nl */
        mov     %r8, -40(%rbp)      /* nm */
        mov     %r9, -48(%rbp)      /* E */

        /* Load pointer arguments from stack */
        mov     16(%rbp), %rax      /* A */
        mov     %rax, -56(%rbp)
        mov     24(%rbp), %rax      /* B */
        mov     %rax, -64(%rbp)
        mov     32(%rbp), %rax      /* F */
        mov     %rax, -72(%rbp)
        mov     40(%rbp), %rax      /* C */
        mov     %rax, -80(%rbp)
        mov     48(%rbp), %rax      /* D */
        mov     %rax, -88(%rbp)
        mov     56(%rbp), %rax      /* G */
        mov     %rax, -96(%rbp)

        /* ---- Compute E = A * B ---- */
        mov     -8(%rbp), %r12      /* ni */
        mov     -16(%rbp), %r13     /* nj */
        mov     -24(%rbp), %r14     /* nk */
        xor     %r15, %r15          /* i = 0 */
.L_E_i:
        cmp     %r12, %r15
        jge     .L_E_done
        xor     %ebx, %ebx          /* j = 0 */
.L_E_j:
        cmp     %r13, %rbx
        jge     .L_E_next_i
        /* E[i][j] = sum_k A[i][k] * B[k][j] */
        mov     -56(%rbp), %rax     /* A */
        mov     -64(%rbp), %rcx     /* B */
        mov     %r14, %rdx          /* nk */
        mov     %r15, %rsi
        imul    %rdx, %rsi          /* i*nk */
        mov     %rbx, %rdi          /* j */
        xorps   %xmm0, %xmm0
        xor     %r8d, %r8d          /* k = 0 */
.L_E_k:
        cmp     %rdx, %r8
        jge     .L_E_store
        movsd   (%rax,%rsi,8), %xmm1
        movsd   (%rcx,%rdi,8), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        inc     %r8
        inc     %rsi
        add     %rdx, %rdi
        jmp     .L_E_k
.L_E_store:
        mov     -48(%rbp), %rax     /* E */
        mov     %r15, %rsi
        imul    %r13, %rsi          /* i*nj */
        add     %rbx, %rsi
        movsd   %xmm0, (%rax,%rsi,8)
        inc     %rbx
        jmp     .L_E_j
.L_E_next_i:
        inc     %r15
        jmp     .L_E_i
.L_E_done:

        /* ---- Compute F = C * D ---- */
        mov     -16(%rbp), %r12     /* nj */
        mov     -32(%rbp), %r13     /* nl */
        mov     -40(%rbp), %r14     /* nm */
        xor     %r15, %r15          /* i = 0 */
.L_F_i:
        cmp     %r12, %r15
        jge     .L_F_done
        xor     %ebx, %ebx          /* j = 0 */
.L_F_j:
        cmp     %r13, %rbx
        jge     .L_F_next_i
        /* F[i][j] = sum_k C[i][k] * D[k][j] */
        mov     -80(%rbp), %rax     /* C */
        mov     -88(%rbp), %rcx     /* D */
        mov     %r14, %rdx          /* nm */
        mov     %r15, %rsi
        imul    %rdx, %rsi          /* i*nm */
        mov     %rbx, %rdi          /* j */
        xorps   %xmm0, %xmm0
        xor     %r8d, %r8d          /* k = 0 */
.L_F_k:
        cmp     %rdx, %r8
        jge     .L_F_store
        movsd   (%rax,%rsi,8), %xmm1
        movsd   (%rcx,%rdi,8), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        inc     %r8
        inc     %rsi
        add     %rdx, %rdi
        jmp     .L_F_k
.L_F_store:
        mov     -72(%rbp), %rax     /* F */
        mov     %r15, %rsi
        imul    %r13, %rsi          /* i*nl */
        add     %rbx, %rsi
        movsd   %xmm0, (%rax,%rsi,8)
        inc     %rbx
        jmp     .L_F_j
.L_F_next_i:
        inc     %r15
        jmp     .L_F_i
.L_F_done:

        /* ---- Compute G = E * F ---- */
        mov     -8(%rbp), %r12      /* ni */
        mov     -32(%rbp), %r13     /* nl */
        mov     -16(%rbp), %r14     /* nj */
        xor     %r15, %r15          /* i = 0 */
.L_G_i:
        cmp     %r12, %r15
        jge     .L_G_done
        xor     %ebx, %ebx          /* j = 0 */
.L_G_j:
        cmp     %r13, %rbx
        jge     .L_G_next_i
        /* G[i][j] = sum_k E[i][k] * F[k][j] */
        mov     -48(%rbp), %rax     /* E */
        mov     -72(%rbp), %rcx     /* F */
        mov     %r14, %rdx          /* nj */
        mov     %r15, %rsi
        imul    %rdx, %rsi          /* i*nj */
        mov     %rbx, %rdi          /* j */
        xorps   %xmm0, %xmm0
        xor     %r8d, %r8d          /* k = 0 */
.L_G_k:
        cmp     %rdx, %r8
        jge     .L_G_store
        movsd   (%rax,%rsi,8), %xmm1
        movsd   (%rcx,%rdi,8), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        inc     %r8
        inc     %rsi
        add     %rdx, %rdi
        jmp     .L_G_k
.L_G_store:
        mov     -96(%rbp), %rax     /* G */
        mov     %r15, %rsi
        imul    %r13, %rsi          /* i*nl */
        add     %rbx, %rsi
        movsd   %xmm0, (%rax,%rsi,8)
        inc     %rbx
        jmp     .L_G_j
.L_G_next_i:
        inc     %r15
        jmp     .L_G_i
.L_G_done:

        add     $80, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mm3, .-mm3
