        .text
        .globl  mm3
        .type   mm3, @function

/* 
  mm3(long ni, long nj, long nk, long nl, long nm,
      double *E, const double *A, const double *B,
      double *F, const double *C, const double *D, double *G)

  System V AMD64 calling convention:
    rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    then stack: A at 8(%rsp), B at 16(%rsp), F at 24(%rsp),
                C at 32(%rsp), D at 40(%rsp), G at 48(%rsp)
    (all after pushing rbp etc.)
*/

mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $80, %rsp

        /* Save variables in callee-saved registers (we will restore them later) */
        mov     %rdi, %r12          /* ni */
        mov     %rsi, %r13          /* nj */
        mov     %rdx, %r14          /* nk */
        mov     %rcx, %r15          /* nl */
        mov     %r8, %rbx           /* nm */
        /* r9 = E, keep in caller-saved? we'll store it too */
        mov     %r9, -8(%rbp)       /* E */

        /* Load pointers from stack (after pushing 5 regs + rbp = 48 bytes + 8 return addr = 56) */
        mov     16(%rbp), %rax      /* A ( at rbp+16 ) */
        mov     %rax, -16(%rbp)
        mov     24(%rbp), %rax      /* B */
        mov     %rax, -24(%rbp)
        mov     32(%rbp), %rax      /* F */
        mov     %rax, -32(%rbp)
        mov     40(%rbp), %rax      /* C */
        mov     %rax, -40(%rbp)
        mov     48(%rbp), %rax      /* D */
        mov     %rax, -48(%rbp)
        mov     56(%rbp), %rax      /* G */
        mov     %rax, -56(%rbp)

        /* ---- Compute E = A (ni x nk) * B (nk x nj) ---- */
        xor     %r8, %r8            /* i = 0 */
.L_loop_i_E:
        cmp     %r12, %r8
        jge     .L_done_E
        xor     %r9, %r9            /* j = 0 */
.L_loop_j_E:
        cmp     %r13, %r9
        jge     .L_next_i_E
        /* compute E[i][j] = sum_k A[i][k]*B[k][j] */
        mov     -16(%rbp), %rax     /* A */
        mov     -24(%rbp), %rcx     /* B */
        mov     %r14, %rdx          /* nk */
        /* offset i*nk for A */
        mov     %r8, %r10
        imul    %rdx, %r10
        /* column j for B (row 0) */
        mov     %r9, %r11
        xorps   %xmm0, %xmm0
        xor     %ebx, %ebx          /* k = 0 (use ebx, but we save rbx) */
.L_loop_k_E:
        cmp     %rdx, %rbx
        jge     .L_store_E
        movsd   (%rax,%r10,8), %xmm1
        movsd   (%rcx,%r11,8), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        inc     %rbx
        inc     %r10
        add     %rdx, %r11
        jmp     .L_loop_k_E
.L_store_E:
        mov     -8(%rbp), %r10      /* E base */
        mov     %r8, %r11
        imul    %r13, %r11          /* i*nj */
        add     %r9, %r11
        movsd   %xmm0, (%r10,%r11,8)
        inc     %r9
        jmp     .L_loop_j_E
.L_next_i_E:
        inc     %r8
        jmp     .L_loop_i_E
.L_done_E:

        /* ---- Compute F = C (nj x nm) * D (nm x nl) ---- */
        mov     %r13, %r8           /* nj */
        mov     %r15, %r9           /* nl */
        xor     %r10, %r10          /* i = 0 */
.L_loop_i_F:
        cmp     %r8, %r10
        jge     .L_done_F
        xor     %r11, %r11          /* j = 0 */
.L_loop_j_F:
        cmp     %r9, %r11
        jge     .L_next_i_F
        mov     -40(%rbp), %rax     /* C */
        mov     -48(%rbp), %rcx     /* D */
        mov     %rbx, %rdx          /* nm */
        mov     %r10, %rsi
        imul    %rdx, %rsi          /* i*nm */
        mov     %r11, %rdi          /* j */
        xorps   %xmm0, %xmm0
        xor     %ebp, %ebp          /* k = 0 (but rbp is used as frame pointer! cannot) */
        /* use r12, but it's saved; we can use it for k */
        xor     %r12d, %r12d        /* k = 0 */
.L_loop_k_F:
        cmp     %rdx, %r12
        jge     .L_store_F
        movsd   (%rax,%rsi,8), %xmm1
        movsd   (%rcx,%rdi,8), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        inc     %r12
        inc     %rsi
        add     %rdx, %rdi
        jmp     .L_loop_k_F
.L_store_F:
        mov     -32(%rbp), %rsi     /* F base */
        mov     %r10, %rdi
        imul    %r9, %rdi           /* i*nl */
        add     %r11, %rdi
        movsd   %xmm0, (%rsi,%rdi,8)
        inc     %r11
        jmp     .L_loop_j_F
.L_next_i_F:
        inc     %r10
        jmp     .L_loop_i_F
.L_done_F:

        /* ---- Compute G = E (ni x nj) * F (nj x nl) ---- */
        mov     %r12, %r8           /* ni (restore) */
        mov     %r15, %r9           /* nl */
        xor     %r10, %r10          /* i = 0 */
.L_loop_i_G:
        cmp     %r8, %r10
        jge     .L_done_G
        xor     %r11, %r11          /* j = 0 */
.L_loop_j_G:
        cmp     %r9, %r11
        jge     .L_next_i_G
        mov     -8(%rbp), %rax      /* E */
        mov     -32(%rbp), %rcx     /* F */
        mov     %r13, %rdx          /* nj */
        mov     %r10, %rsi
        imul    %rdx, %rsi          /* i*nj */
        mov     %r11, %rdi          /* j for F */
        xorps   %xmm0, %xmm0
        xor     %ebx, %ebx          /* k = 0 */
.L_loop_k_G:
        cmp     %rdx, %rbx
        jge     .L_store_G
        movsd   (%rax,%rsi,8), %xmm1
        movsd   (%rcx,%rdi,8), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        inc     %rbx
        inc     %rsi
        add     %rdx, %rdi
        jmp     .L_loop_k_G
.L_store_G:
        mov     -56(%rbp), %rsi     /* G base */
        mov     %r10, %rdi
        imul    %r9, %rdi           /* i*nl */
        add     %r11, %rdi
        movsd   %xmm0, (%rsi,%rdi,8)
        inc     %r11
        jmp     .L_loop_j_G
.L_next_i_G:
        inc     %r10
        jmp     .L_loop_i_G
.L_done_G:

        /* Restore callee-saved registers */
        add     $80, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mm3, .-mm3
