/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 * G = (A * B) * (C * D)
 * E and F are scratch.
 *
 * Sizes are positive. Row-major storage.
 * x86-64 System V, AT&T syntax, using SSE2 scalar ops.
 */
.text
.globl mm3
mm3:
    /* prologue */
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $96, %rsp          /* local storage for parameters */

    /* save the parameters in locals */
    movq %rdi, -144(%rbp)    /* ni */
    movq %rsi, -136(%rbp)    /* nj */
    movq %rdx, -128(%rbp)    /* nk */
    movq %rcx, -120(%rbp)    /* nl */
    movq %r8,  -112(%rbp)    /* nm */
    movq %r9,  -104(%rbp)    /* E */

    movq 16(%rbp), %rax
    movq %rax, -96(%rbp)     /* A */
    movq 24(%rbp), %rax
    movq %rax, -88(%rbp)     /* B */
    movq 32(%rbp), %rax
    movq %rax, -80(%rbp)     /* F scratch */
    movq 40(%rbp), %rax
    movq %rax, -72(%rbp)     /* C */
    movq 48(%rbp), %rax
    movq %rax, -64(%rbp)     /* D */
    movq 56(%rbp), %rax
    movq %rax, -56(%rbp)     /* G */

    /* -----------------------------------------------------------
     * 1.  E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
     * --------------------------------------------------------- */
    xorq %r8, %r8            /* i = 0 */
.L1_outer:
    movq -144(%rbp), %rax
    cmpq %rax, %r8
    jge  .L1_done            /* if i >= ni, done */

    xorq %r9, %r9            /* j = 0 */
.L1_inner:
    movq -136(%rbp), %rax
    cmpq %rax, %r9
    jge  .L1_next_i          /* if j >= nj, next i */

    /* A_row = A + i*nk (double) */
    movq -96(%rbp), %r11     /* A */
    movq -128(%rbp), %rax    /* nk */
    imulq %r8, %rax          /* i*nk */
    shlq  $3, %rax           /* *8 */
    addq  %rax, %r11

    /* B_col = B + j (double) */
    movq -88(%rbp), %r12     /* B */
    movq %r9, %rax
    shlq $3, %rax            /* j*8 */
    addq %rax, %r12

    /* sum = 0.0 */
    xorpd %xmm0, %xmm0

    /* stride for B = nj*8 */
    movq -136(%rbp), %rdx
    shlq $3, %rdx            /* nj*8 */

    xorq %r10, %r10          /* k = 0 */
.L1_k:
    movq -128(%rbp), %rax
    cmpq %rax, %r10
    jge  .L1_k_done          /* if k >= nk, done */

    movsd (%r11), %xmm1      /* A[i][k] */
    movsd (%r12), %xmm2      /* B[k][j] */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %r11            /* A_ptr += 8 */
    addq %rdx, %r12          /* B_ptr += nj*8 */
    incq %r10
    jmp  .L1_k
.L1_k_done:

    /* E[i*nj + j] = sum */
    movq -104(%rbp), %rax    /* E */
    movq -136(%rbp), %rdx    /* nj */
    imulq %r8, %rdx          /* i*nj */
    addq  %r9, %rdx          /* i*nj + j */
    shlq  $3, %rdx
    addq  %rax, %rdx
    movsd %xmm0, (%rdx)

    incq %r9
    jmp .L1_inner
.L1_next_i:
    incq %r8
    jmp .L1_outer
.L1_done:

    /* -----------------------------------------------------------
     * 2.  F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
     * --------------------------------------------------------- */
    xorq %r8, %r8            /* i = 0 over rows of C (nj) */
.L2_outer:
    movq -136(%rbp), %rax    /* nj */
    cmpq %rax, %r8
    jge  .L2_done

    xorq %r9, %r9            /* j = 0 over cols of D (nl) */
.L2_inner:
    movq -120(%rbp), %rax    /* nl */
    cmpq %rax, %r9
    jge  .L2_next_i

    /* C_row = C + i*nm */
    movq -72(%rbp), %r11     /* C */
    movq -112(%rbp), %rax    /* nm */
    imulq %r8, %rax
    shlq  $3, %rax
    addq  %rax, %r11

    /* D_col = D + j */
    movq -64(%rbp), %r12     /* D */
    movq %r9, %rax
    shlq $3, %rax
    addq %rax, %r12

    xorpd %xmm0, %xmm0

    /* stride for D = nl*8 */
    movq -120(%rbp), %rdx
    shlq $3, %rdx

    xorq %r10, %r10          /* k = 0 */
.L2_k:
    movq -112(%rbp), %rax    /* nm */
    cmpq %rax, %r10
    jge  .L2_k_done

    movsd (%r11), %xmm1      /* C[i][k] */
    movsd (%r12), %xmm2      /* D[k][j] */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %r11
    addq %rdx, %r12
    incq %r10
    jmp  .L2_k
.L2_k_done:

    /* F[i*nl + j] = sum */
    movq -80(%rbp), %rax     /* F */
    movq -120(%rbp), %rdx    /* nl */
    imulq %r8, %rdx          /* i*nl */
    addq  %r9, %rdx
    shlq  $3, %rdx
    addq  %rax, %rdx
    movsd %xmm0, (%rdx)

    incq %r9
    jmp .L2_inner
.L2_next_i:
    incq %r8
    jmp .L2_outer
.L2_done:

    /* -----------------------------------------------------------
     * 3.  G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
     * --------------------------------------------------------- */
    xorq %r8, %r8            /* i = 0 over rows of E (ni) */
.L3_outer:
    movq -144(%rbp), %rax    /* ni */
    cmpq %rax, %r8
    jge  .L3_done

    xorq %r9, %r9            /* j = 0 over cols of F (nl) */
.L3_inner:
    movq -120(%rbp), %rax    /* nl */
    cmpq %rax, %r9
    jge  .L3_next_i

    /* E_row = E + i*nj */
    movq -104(%rbp), %r11    /* E */
    movq -136(%rbp), %rax    /* nj */
    imulq %r8, %rax
    shlq  $3, %rax
    addq  %rax, %r11

    /* F_col = F + j */
    movq -80(%rbp), %r12     /* F */
    movq %r9, %rax
    shlq $3, %rax
    addq %rax, %r12

    xorpd %xmm0, %xmm0

    /* stride for F = nl*8 */
    movq -120(%rbp), %rdx
    shlq $3, %rdx

    xorq %r10, %r10          /* k = 0 over inner dimension (nj) */
.L3_k:
    movq -136(%rbp), %rax    /* nj */
    cmpq %rax, %r10
    jge  .L3_k_done

    movsd (%r11), %xmm1      /* E[i][k] */
    movsd (%r12), %xmm2      /* F[k][j] */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %r11
    addq %rdx, %r12
    incq %r10
    jmp  .L3_k
.L3_k_done:

    /* G[i*nl + j] = sum */
    movq -56(%rbp), %rax     /* G */
    movq -120(%rbp), %rdx    /* nl */
    imulq %r8, %rdx          /* i*nl */
    addq  %r9, %rdx
    shlq  $3, %rdx
    addq  %rax, %rdx
    movsd %xmm0, (%rdx)

    incq %r9
    jmp .L3_inner
.L3_next_i:
    incq %r8
    jmp .L3_outer
.L3_done:

    /* epilogue */
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
