        .text
        .globl  mm3
        .type   mm3, @function

/* 
  mm3(long ni, long nj, long nk, long nl, long nm,
      double *E, const double *A, const double *B,
      double *F, const double *C, const double *D, double *G)

  Registers used (caller-saved):
    rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    r9  = E,  rsp+8 = A (first stack arg after r9)
    On stack (after return address):
      A: 8(%rsp)
      B: 16(%rsp)
      F: 24(%rsp)
      C: 32(%rsp)
      D: 40(%rsp)
      G: 48(%rsp)
*/

mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $64, %rsp

        /* Save input parameters that we’ll need later (volatile regs) */
        mov     %rdi, -8(%rbp)     /* ni */
        mov     %rsi, -16(%rbp)    /* nj */
        mov     %rdx, -24(%rbp)    /* nk */
        mov     %rcx, -32(%rbp)    /* nl */
        mov     %r8, -40(%rbp)     /* nm */
        mov     %r9, -48(%rbp)     /* E */

        /* Load pointers from stack */
        mov     16(%rbp), %rax     /* A */
        mov     %rax, -56(%rbp)
        mov     24(%rbp), %rax     /* B */
        mov     %rax, -64(%rbp)
        mov     32(%rbp), %rax     /* F */
        mov     %rax, -72(%rbp)
        mov     40(%rbp), %rax     /* C */
        mov     %rax, -80(%rbp)
        mov     48(%rbp), %rax     /* D */
        mov     %rax, -88(%rbp)
        mov     56(%rbp), %rax     /* G */
        mov     %rax, -96(%rbp)

        /* ---- Compute E = A (ni x nk) * B (nk x nj) ---- */
        mov     -8(%rbp), %r12     /* ni */
        mov     -16(%rbp), %r13    /* nj */
        xor     %r14, %r14         /* i = 0 */
.L_loop_i:
        cmp     %r12, %r14
        jge     .L_done_E
        xor     %r15, %r15         /* j = 0 */
.L_loop_j:
        cmp     %r13, %r15
        jge     .L_next_i
        /* compute E[i][j] = sum_k A[i][k]*B[k][j] */
        mov     -56(%rbp), %rax    /* A */
        mov     -64(%rbp), %rcx    /* B */
        mov     -24(%rbp), %rdx    /* nk */
        /* offset i*nk */
        imul    %rdx, %r14, %r8
        /* offset j for B */
        mov     %r15, %r9
        /* index into E = i*nj + j  (but we only need memory address) */
        mov     -48(%rbp), %r10    /* E */
        /* compute base for A[k] and B[k][j] */
        xorps   %xmm0, %xmm0
        xor     %r11d, %r11d       /* k = 0 */
.L_loop_k:
        cmp     %rdx, %r11
        jge     .L_store_E
        mov     (%rax,%r8,8), %xmm1   /* A[i][k] */
        mov     (%rcx,%r9,8), %xmm2   /* B[k][j] */
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        inc     %r11
        inc     %r8
        add     %rdx, %r9            /* next row in B, same column j */
        jmp     .L_loop_k
.L_store_E:
        mov     -48(%rbp), %r10
        mov     %r14, %r11
        imul    %r13, %r11, %r11     /* i*nj */
        add     %r15, %r11
        movsd   %xmm0, (%r10,%r11,8)
        inc     %r15
        jmp     .L_loop_j
.L_next_i:
        inc     %r14
        jmp     .L_loop_i
.L_done_E:

        /* ---- Compute F = C (nj x nm) * D (nm x nl) ---- */
        mov     -16(%rbp), %r12     /* nj */
        mov     -32(%rbp), %r13     /* nl */
        xor     %r14, %r14          /* i = 0 */
.L_loop_i_F:
        cmp     %r12, %r14
        jge     .L_done_F
        xor     %r15, %r15          /* j = 0 */
.L_loop_j_F:
        cmp     %r13, %r15
        jge     .L_next_i_F
        mov     -80(%rbp), %rax     /* C */
        mov     -88(%rbp), %rcx     /* D */
        mov     -40(%rbp), %rdx     /* nm */
        imul    %rdx, %r14, %r8     /* i* nm */
        mov     %r15, %r9           /* j for D */
        xorps   %xmm0, %xmm0
        xor     %r11d, %r11d        /* k = 0 */
.L_loop_k_F:
        cmp     %rdx, %r11
        jge     .L_store_F
        mov     (%rax,%r8,8), %xmm1
        mov     (%rcx,%r9,8), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        inc     %r11
        inc     %r8
        add     %rdx, %r9
        jmp     .L_loop_k_F
.L_store_F:
        mov     -72(%rbp), %r10      /* F base */
        mov     %r14, %r11
        imul    %r13, %r11, %r11     /* i*nl */
        add     %r15, %r11
        movsd   %xmm0, (%r10,%r11,8)
        inc     %r15
        jmp     .L_loop_j_F
.L_next_i_F:
        inc     %r14
        jmp     .L_loop_i_F
.L_done_F:

        /* ---- Compute G = E (ni x nj) * F (nj x nl) ---- */
        mov     -8(%rbp), %r12      /* ni */
        mov     -32(%rbp), %r13     /* nl */
        xor     %r14, %r14          /* i = 0 */
.L_loop_i_G:
        cmp     %r12, %r14
        jge     .L_done_G
        xor     %r15, %r15          /* j = 0 */
.L_loop_j_G:
        cmp     %r13, %r15
        jge     .L_next_i_G
        mov     -48(%rbp), %rax     /* E */
        mov     -72(%rbp), %rcx     /* F */
        mov     -16(%rbp), %rdx     /* nj */
        imul    %rdx, %r14, %r8     /* i*nj */
        mov     %r15, %r9           /* j for F */
        xorps   %xmm0, %xmm0
        xor     %r11d, %r11d        /* k = 0 */
.L_loop_k_G:
        cmp     %rdx, %r11
        jge     .L_store_G
        mov     (%rax,%r8,8), %xmm1
        mov     (%rcx,%r9,8), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        inc     %r11
        inc     %r8
        add     %rdx, %r9
        jmp     .L_loop_k_G
.L_store_G:
        mov     -96(%rbp), %r10     /* G base */
        mov     %r14, %r11
        imul    %r13, %r11, %r11     /* i*nl */
        add     %r15, %r11
        movsd   %xmm0, (%r10,%r11,8)
        inc     %r15
        jmp     .L_loop_j_G
.L_next_i_G:
        inc     %r14
        jmp     .L_loop_i_G
.L_done_G:

        add     $64, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mm3, .-mm3
