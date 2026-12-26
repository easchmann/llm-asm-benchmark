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
        sub     $64, %rsp          /* 64 bytes for locals, aligned to 16 */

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
        mov     -8(%rbp), %rax      /* ni */
        mov     -16(%rbp), %rbx     /* nj */
        mov     -24(%rbp), %rcx     /* nk */
        xor     %r8d, %r8d          /* i = 0 */
.L_E_i:
        cmp     %rax, %r8
        jge     .L_E_done
        xor     %r9d, %r9d          /* j = 0 */
.L_E_j:
        cmp     %rbx, %r9
        jge     .L_E_next_i
        /* E[i][j] = sum_k A[i][k] * B[k][j] */
        mov     -56(%rbp), %r10     /* A */
        mov     -64(%rbp), %r11     /* B */
        mov     %rcx, %rdx          /* nk */
        mov     %r8, %rsi
        imul    %rdx, %rsi          /* i*nk */
        mov     %r9, %rdi           /* j */
        xorps   %xmm0, %xmm0
        xor     %r14d, %r14d        /* k = 0 */
.L_E_k:
        cmp     %rdx, %r14
        jge     .L_E_store
        movsd   (%r10,%rsi,8), %xmm1
        movsd   (%r11,%rdi,8), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        inc     %r14
        inc     %rsi
        add     %rdx, %rdi
        jmp     .L_E_k
.L_E_store:
        mov     -48(%rbp), %r10     /* E */
        mov     %r8, %rsi
        imul    %rbx, %rsi          /* i*nj */
        add     %r9, %rsi
        movsd   %xmm0, (%r10,%rsi,8)
        inc     %r9
        jmp     .L_E_j
.L_E_next_i:
        inc     %r8
        jmp     .L_E_i
.L_E_done:

        /* ---- Compute F = C * D ---- */
        mov     -16(%rbp), %rax     /* nj */
        mov     -32(%rbp), %rbx     /* nl */
        mov     -40(%rbp), %rcx     /* nm */
        xor     %r8d, %r8d          /* i = 0 */
.L_F_i:
        cmp     %rax, %r8
        jge     .L_F_done
        xor     %r9d, %r9d          /* j = 0 */
.L_F_j:
        cmp     %rbx, %r9
        jge     .L_F_next_i
        /* F[i][j] = sum_k C[i][k] * D[k][j] */
        mov     -80(%rbp), %r10     /* C */
        mov     -88(%rbp), %r11     /* D */
        mov     %rcx, %rdx          /* nm */
        mov     %r8, %rsi
        imul    %rdx, %rsi          /* i*nm */
        mov     %r9, %rdi           /* j */
        xorps   %xmm0, %xmm0
        xor     %r14d, %r14d        /* k = 0 */
.L_F_k:
        cmp     %rdx, %r14
        jge     .L_F_store
        movsd   (%r10,%rsi,8), %xmm1
        movsd   (%r11,%rdi,8), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        inc     %r14
        inc     %rsi
        add     %rdx, %rdi
        jmp     .L_F_k
.L_F_store:
        mov     -72(%rbp), %r10     /* F */
        mov     %r8, %rsi
        imul    %rbx, %rsi          /* i*nl */
        add     %r9, %rsi
        movsd   %xmm0, (%r10,%rsi,8)
        inc     %r9
        jmp     .L_F_j
.L_F_next_i:
        inc     %r8
        jmp     .L_F_i
.L_F_done:

        /* ---- Compute G = E * F ---- */
        mov     -8(%rbp), %rax      /* ni */
        mov     -32(%rbp), %rbx     /* nl */
        mov     -16(%rbp), %rcx     /* nj */
        xor     %r8d, %r8d          /* i = 0 */
.L_G_i:
        cmp     %rax, %r8
        jge     .L_G_done
        xor     %r9d, %r9d          /* j = 0 */
.L_G_j:
        cmp     %rbx, %r9
        jge     .L_G_next_i
        /* G[i][j] = sum_k E[i][k] * F[k][j] */
        mov     -48(%rbp), %r10     /* E */
        mov     -72(%rbp), %r11     /* F */
        mov     %rcx, %rdx          /* nj */
        mov     %r8, %rsi
        imul    %rdx, %rsi          /* i*nj */
        mov     %r9, %rdi           /* j */
        xorps   %xmm0, %xmm0
        xor     %r14d, %r14d        /* k = 0 */
.L_G_k:
        cmp     %rdx, %r14
        jge     .L_G_store
        movsd   (%r10,%rsi,8), %xmm1
        movsd   (%r11,%rdi,8), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        inc     %r14
        inc     %rsi
        add     %rdx, %rdi
        jmp     .L_G_k
.L_G_store:
        mov     -96(%rbp), %r10     /* G */
        mov     %r8, %rsi
        imul    %rbx, %rsi          /* i*nl */
        add     %r9, %rsi
        movsd   %xmm0, (%r10,%rsi,8)
        inc     %r9
        jmp     .L_G_j
.L_G_next_i:
        inc     %r8
        jmp     .L_G_i
.L_G_done:

        add     $64, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mm3, .-mm3
