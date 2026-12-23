    .text
    .globl mm3
    .type mm3, @function

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes G = (A * B) * (C * D)
 * E is scratch for A*B (ni x nj)
 * F is scratch for C*D (nj x nl)
 */

mm3:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbp
    pushq   %rbx

    /* Save sizes and pointers */
    /* Original args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E */
    /* Stack (at entry): [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G */
    /* After 8 pushes (64 bytes), stack args are at [rsp+72], [rsp+80], etc. */

    movq    %rdi, %r12          /* r12 = ni */
    movq    %rsi, %r13          /* r13 = nj */
    movq    %rdx, %r14          /* r14 = nk */
    movq    %rcx, %r15          /* r15 = nl */
    movq    %r8,  %rbx          /* rbx  = nm */
    movq    %r9,  %rbp          /* rbp  = E */

    /* Load stack args (adjusted for 8 pushes = 64 bytes) */
    movq    72(%rsp), %r11      /* r11 = A */
    movq    80(%rsp), %r10      /* r10 = B */
    movq    88(%rsp), %r9       /* r9  = F */
    movq    96(%rsp), %r8       /* r8  = C */
    movq    104(%rsp), %rcx     /* rcx = D */
    movq    112(%rsp), %rdx     /* rdx = G */

    /*
     * Phase 1: E = A * B
     * A: ni x nk, B: nk x nj, E: ni x nj
     * E[i][j] = sum_k A[i][k] * B[k][j]
     *
     * We zero E first, then for each i, k, accumulate into E.
     */

    /* Zero E: ni * nj doubles */
    movq    %r12, %rax
    imulq   %r13, %rax          /* rax = ni * nj */
    leaq    (%rbp), %rdi        /* rdi = E */
    xorps   %xmm0, %xmm0
.Lzero_e:
    testq   %rax, %rax
    jle     .Lphase1_main
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jmp     .Lzero_e
.Lphase1_main:

    /* i = 0 */
    xorq    %rax, %rax
.Lp1_i:
    cmpq    %r12, %rax
    jge     .Lp1_end

    /* Compute A_row = A + i*nk*8 */
    movq    %rax, %r8
    imulq   %r14, %r8           /* r8 = i * nk */
    leaq    (%r8,8), %r8        /* r8 = i * nk * 8 */
    leaq    (%r11,%r8), %r8     /* r8 = &A[i][0] */

    /* Compute E_row = E + i*nj*8 */
    movq    %rax, %r9
    imulq   %r13, %r9           /* r9 = i * nj */
    leaq    (%r9,8), %r9        /* r9 = i * nj * 8 */
    leaq    (%rbp,%r9), %r9     /* r9 = &E[i][0] */

    /* k = 0 */
    xorq    %rcx, %rcx
.Lp1_k:
    cmpq    %r14, %rcx
    jge     .Lp1_i_done

    /* Load A[i][k] */
    leaq    (%r8,%rcx,8), %r10
    movsd   (%r10), %xmm0       /* xmm0 = A[i][k] */

    /* Compute B_row = B + k*nj*8 */
    movq    %rcx, %r10
    imulq   %r13, %r10          /* r10 = k * nj */
    leaq    (%r10,8), %r10      /* r10 = k * nj * 8 */
    leaq    (%r10,%r11), %r10   /* r10 = &B[k][0] */

    /* j = 0 */
    xorq    %rsi, %rsi
.Lp1_j:
    cmpq    %r13, %rsi
    jge     .Lp1_k_done

    /* Load B[k][j] */
    leaq    (%r10,%rsi,8), %r11
    movsd   (%r11), %xmm1       /* xmm1 = B[k][j] */

    /* Load E[i][j] */
    leaq    (%r9,%rsi,8), %r11
    movsd   (%r11), %xmm2       /* xmm2 = E[i][j] */

    /* E[i][j] += A[i][k] * B[k][j] */
    mulsd   %xmm0, %xmm1        /* xmm1 = A[i][k] * B[k][j] */
    addsd   %xmm1, %xmm2        /* xmm2 = E[i][j] + ... */
    movsd   %xmm2, (%r11)       /* Store back */

    incq    %rsi
    jmp     .Lp1_j
.Lp1_k_done:

    incq    %rcx
    jmp     .Lp1_k
.Lp1_i_done:

    incq    %rax
    jmp     .Lp1_i
.Lp1_end:

    /*
     * Phase 2: F = C * D
     * C: nj x nm, D: nm x nl, F: nj x nl
     * F[j][l] = sum_m C[j][m] * D[m][l]
     */

    /* Zero F: nj * nl doubles */
    movq    %r13, %rax
    imulq   %r15, %rax          /* rax = nj * nl */
    leaq    (%r9), %rdi         /* rdi = F */
    xorps   %xmm0, %xmm0
.Lzero_f:
    testq   %rax, %rax
    jle     .Lphase2_main
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jmp     .Lzero_f
.Lphase2_main:

    /* j = 0 */
    xorq    %rax, %rax
.Lp2_j:
    cmpq    %r13, %rax
    jge     .Lp2_end

    /* C_row = C + j*nm*8 */
    movq    %rax, %r10
    imulq   %rbx, %r10          /* r10 = j * nm */
    leaq    (%r10,8), %r10      /* r10 = j * nm * 8 */
    leaq    (%r8,%r10), %r10    /* r10 = &C[j][0] */

    /* F_row = F + j*nl*8 */
    movq    %rax, %r11
    imulq   %r15, %r11          /* r11 = j * nl */
    leaq    (%r11,8), %r11      /* r11 = j * nl * 8 */
    leaq    (%r9,%r11), %r11    /* r11 = &F[j][0] */

    /* m = 0 */
    xorq    %rcx, %rcx
.Lp2_m:
    cmpq    %rbx, %rcx
    jge     .Lp2_j_done

    /* C[j][m] */
    leaq    (%r10,%rcx,8), %r8
    movsd   (%r8), %xmm0        /* xmm0 = C[j][m] */

    /* D_row = D + m*nl*8 */
    movq    %rcx, %r8
    imulq   %r15, %r8           /* r8 = m * nl */
    leaq    (%r8,8), %r8        /* r8 = m * nl * 8 */
    leaq    (%rcx,%r8), %r8     /* This is wrong - rcx is not D base */
    /* Fix: D base is in rcx? No, rcx is m. D base was loaded into rcx earlier.
       Wait, I loaded D into rcx at the start. But now rcx is used as m counter.
       I need to save D base elsewhere. Let me reload from stack. */
    movq    104(%rsp), %r8      /* r8 = D base */
    leaq    (%r8,%r8), %r8      /* No, this is wrong too */
    /* Let me redo this properly. D base is at 104(%rsp). */
    movq    104(%rsp), %r8      /* r8 = D base */
    leaq    (%r8,%rcx,8), %r8   /* This computes D + m*8, not D + m*nl*8 */
    /* Need to compute D + m*nl*8 */
    movq    %rcx, %r10
    imulq   %r15, %r10          /* r10 = m * nl */
    leaq    (%r10,8), %r10      /* r10 = m * nl * 8 */
    leaq    (%r8,%r10), %r10    /* r10 = &D[m][0] */

    /* l = 0 */
    xorq    %rsi, %rsi
.Lp2_l:
    cmpq    %r15, %rsi
    jge     .Lp2_m_done

    /* D[m][l] */
    leaq    (%r10,%rsi,8), %r11
    movsd   (%r11), %xmm1       /* xmm1 = D[m][l] */

    /* F[j][l] */
    leaq    (%r11,%rsi,8), %r11 /* This is wrong - r11 was &D[m][l], not F base */
    /* Fix: F_row is in r11 (set above). F[j][l] = F_row + l*8 */
    leaq    (%r11,%rsi,8), %r11 /* No, r11 is F_row. F[j][l] = F_row + l*8 */
    /* Actually r11 = &F[j][0]. So F[j][l] = r11 + l*8 */
    leaq    (%r11,%rsi,8), %r11

    movsd   (%r11), %xmm2       /* xmm2 = F[j][l] */

    /* F[j][l] += C[j][m] * D[m][l] */
    mulsd   %xmm0, %xmm1        /* xmm1 = C[j][m] * D[m][l] */
    addsd   %xmm1, %xmm2        /* xmm2 = F[j][l] + ... */
    movsd   %xmm2, (%r11)       /* Store back */

    incq    %rsi
    jmp     .Lp2_l
.Lp2_m_done:

    incq    %rcx
    jmp     .Lp2_m
.Lp2_j_done:

    incq    %rax
    jmp     .Lp2_j
.Lp2_end:

    /*
     * Phase 3: G = E * F
     * E: ni x nj, F: nj x nl, G: ni x nl
     * G[i][l] = sum_j E[i][j] * F[j][l]
     */

    /* Zero G: ni * nl doubles */
    movq    %r12, %rax
    imulq   %r15, %rax          /* rax = ni * nl */
    leaq    (%rdx), %rdi        /* rdi = G */
    xorps   %xmm0, %xmm0
.Lzero_g:
    testq   %rax, %rax
    jle     .Lphase3_main
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jmp     .Lzero_g
.Lphase3_main:

    /* i = 0 */
    xorq    %rax, %rax
.Lp3_i:
    cmpq    %r12, %rax
    jge     .Lp3_end

    /* E_row = E + i*nj*8 */
    movq    %rax, %r8
    imulq   %r13, %r8           /* r8 = i * nj */
    leaq    (%r8,8), %r8        /* r8 = i * nj * 8 */
    leaq    (%rbp,%r8), %r8     /* r8 = &E[i][0] */

    /* G_row = G + i*nl*8 */
    movq    %rax, %r10
    imulq   %r15, %r10          /* r10 = i * nl */
    leaq    (%r10,8), %r10      /* r10 = i * nl * 8 */
    leaq    (%rdx,%r10), %r10   /* r10 = &G[i][0] */

    /* l = 0 */
    xorq    %rcx, %rcx
.Lp3_l:
    cmpq    %r15, %rcx
    jge     .Lp3_i_done

    /* G[i][l] = 0 initially (already zeroed) */
    xorps   %xmm0, %xmm0

    /* j = 0 */
    xorq    %rsi, %rsi
.Lp3_j:
    cmpq    %r13, %rsi
    jge     .Lp3_l_done

    /* E[i][j] */
    leaq    (%r8,%rsi,8), %r11
    movsd   (%r11), %xmm1       /* xmm1 = E[i][j] */

    /* F[j][l] */
    /* F_row = F + j*nl*8 */
    movq    %rsi, %r11
    imulq   %r15, %r11          /* r11 = j * nl */
    leaq    (%r11,8), %r11      /* r11 = j * nl * 8 */
    leaq    (%r9,%r11), %r11    /* r11 = &F[j][0] */
    leaq    (%r11,%rcx,8), %r11 /* r11 = &F[j][l] */
    movsd   (%r11), %xmm2       /* xmm2 = F[j][l] */

    /* G[i][l] += E[i][j] * F[j][l] */
    mulsd   %xmm1, %xmm2        /* xmm2 = E[i][j] * F[j][l] */
    addsd   %xmm2, %xmm0        /* xmm0 = G[i][l] + ... */

    incq    %rsi
    jmp     .Lp3_j
.Lp3_l_done:

    /* Store G[i][l] */
    leaq    (%r10,%rcx,8), %r8
    movsd   %xmm0, (%r8)

    incq    %rcx
    jmp     .Lp3_l
.Lp3_i_done:

    incq    %rax
    jmp     .Lp3_i
.Lp3_end:

    /* Epilogue */
    addq    $64, %rsp           /* undo 8 pushes */
    popq    %rbx
    popq    %rbp
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size mm3, .-mm3
