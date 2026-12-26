/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 * Computes:
 *   E = A * B          (ni x nj)
 *   F = C * D          (nj x nl)
 *   G = E * F          (ni x nl)
 *
 * All matrices are row-major.
 * System V calling convention, x86-64 Linux.
 * Uses SSE2 for scalar double precision operations.
 */

.text
.globl mm3
.type mm3, @function

mm3:
    /*
     * Save callee-saved registers and set up stack frame.
     *
     * Arguments:
     *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
     *   [rsp+0]  = return address
     *   [rsp+8]  = A
     *   [rsp+16] = B
     *   [rsp+24] = F
     *   [rsp+32] = C
     *   [rsp+40] = D
     *   [rsp+48] = G
     *
     * After 10 pushes, rsp = orig_rsp - 80
     * So A is at [rsp + 88], B at [rsp+96], F at [rsp+104],
     * C at [rsp+112], D at [rsp+120], G at [rsp+128]
     */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %r9

    /* Load sizes into callee-saved registers */
    movq    %rdi, %r12      /* r12 = ni */
    movq    %rsi, %r13      /* r13 = nj */
    movq    %rdx, %r14      /* r14 = nk */
    movq    %rcx, %r15      /* r15 = nl */
    /* r8 = nm (already loaded, will reload from stack after push) */

    /* Load pointer arguments from stack */
    movq    88(%rsp),  %rbp   /* rbp = A */
    movq    96(%rsp),  %rbx   /* rbx = B */
    movq    104(%rsp), %r10   /* r10 = F */
    movq    112(%rsp), %r11   /* r11 = C */
    movq    120(%rsp), %rdi   /* rdi = D */
    movq    128(%rsp), %rsi   /* rsi = G */
    movq    72(%rsp),  %r9    /* r9 = E (reload from stack; it was pushed) */
    movq    80(%rsp),  %r8    /* r8 = nm (reload from stack; it was pushed) */

    /*
     * Phase 1: Compute E = A * B
     * E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
     */
    movq    $0, %rax          /* rax = i */
.Louter_E:
    cmpq    %r12, %rax
    jge     .Lend_compute_E

    /* rax = i */
    movq    $0, %rcx          /* rcx = j */
.Lmid_E:
    cmpq    %r13, %rcx
    jge     .Lnext_i_E

    /* Compute dot product for E[i][j] */
    xorpd   %xmm0, %xmm0      /* acc = 0.0 */
    movq    $0, %rdx          /* rdx = k */
.Linner_E:
    cmpq    %r14, %rdx
    jge     .Lstore_E

    /* A[i][k] = A + i*nk*8 + k*8 */
    movq    %r14, %rax2       /* temp = nk */
    mulq    %rax
    shlq    $3, %rax2
    addq    %rbp, %rax2
    addq    %rdx, %rax2
    salq    $3, %rdx
    addq    %rax2, %rdx       /* rdx = &A[i][k] */
    movsd   (%rdx), %xmm1

    /* B[k][j] = B + k*nj*8 + j*8 */
    movq    %r13, %rax3       /* temp = nj */
    mulq    %rdx
    shlq    $3, %rax3
    addq    %rbx, %rax3
    addq    %rcx, %rax3
    salq    $3, %rcx
    addq    %rax3, %rcx       /* rcx = &B[k][j] */
    movsd   (%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Linner_E

.Lstore_E:
    /* Store E[i][j] = E + i*nj*8 + j*8 */
    movq    %r13, %rax
    mulq    %rax
    shlq    $3, %rax
    addq    %r9, %rax
    addq    %rcx, %rax
    salq    $3, %rcx
    addq    %rax, %rcx
    movsd   %xmm0, (%rcx)

    incq    %rcx
    jmp     .Lmid_E

.Lnext_i_E:
    incq    %rax
    jmp     .Louter_E

.Lend_compute_E:
    /*
     * Phase 2: Compute F = C * D
     * F[j][l] = sum_{m=0}^{nm-1} C[j][m] * D[m][l]
     */
    movq    $0, %rax          /* rax = j */
.Louter_F:
    cmpq    %r13, %rax
    jge     .Lend_compute_F

    movq    $0, %rcx          /* rcx = l */
.Lmid_F:
    cmpq    %r15, %rcx
    jge     .Lnext_j_F

    /* Compute dot product for F[j][l] */
    xorpd   %xmm0, %xmm0
    movq    $0, %rdx          /* rdx = m */
.Linner_F:
    cmpq    %r8, %rdx
    jge     .Lstore_F

    /* C[j][m] = C + j*nm*8 + m*8 */
    movq    %r8, %rax2
    mulq    %rax
    shlq    $3, %rax2
    addq    %r11, %rax2
    addq    %rdx, %rax2
    salq    $3, %rdx
    addq    %rax2, %rdx
    movsd   (%rdx), %xmm1

    /* D[m][l] = D + m*nl*8 + l*8 */
    movq    %r15, %rax3
    mulq    %rdx
    shlq    $3, %rax3
    addq    %rdi, %rax3
    addq    %rcx, %rax3
    salq    $3, %rcx
    addq    %rax3, %rcx
    movsd   (%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Linner_F

.Lstore_F:
    /* Store F[j][l] = F + j*nl*8 + l*8 */
    movq    %r15, %rax
    mulq    %rax
    shlq    $3, %rax
    addq    %r10, %rax
    addq    %rcx, %rax
    salq    $3, %rcx
    addq    %rax, %rcx
    movsd   %xmm0, (%rcx)

    incq    %rcx
    jmp     .Lmid_F

.Lnext_j_F:
    incq    %rax
    jmp     .Louter_F

.Lend_compute_F:
    /*
     * Phase 3: Compute G = E * F
     * G[i][l] = sum_{j=0}^{nj-1} E[i][j] * F[j][l]
     */
    movq    $0, %rax          /* rax = i */
.Louter_G:
    cmpq    %r12, %rax
    jge     .Lend_compute_G

    movq    $0, %rcx          /* rcx = l */
.Lmid_G:
    cmpq    %r15, %rcx
    jge     .Lnext_i_G

    /* Compute dot product for G[i][l] */
    xorpd   %xmm0, %xmm0
    movq    $0, %rdx          /* rdx = j */
.Linner_G:
    cmpq    %r13, %rdx
    jge     .Lstore_G

    /* E[i][j] = E + i*nj*8 + j*8 */
    movq    %r13, %rax2
    mulq    %rax
    shlq    $3, %rax2
    addq    %r9, %rax2
    addq    %rdx, %rax2
    salq    $3, %rdx
    addq    %rax2, %rdx
    movsd   (%rdx), %xmm1

    /* F[j][l] = F + j*nl*8 + l*8 */
    movq    %r15, %rax3
    mulq    %rdx
    shlq    $3, %rax3
    addq    %r10, %rax3
    addq    %rcx, %rax3
    salq    $3, %rcx
    addq    %rax3, %rcx
    movsd   (%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Linner_G

.Lstore_G:
    /* Store G[i][l] = G + i*nl*8 + l*8 */
    movq    %r15, %rax
    mulq    %rax
    shlq    $3, %rax
    addq    %rsi, %rax
    addq    %rcx, %rax
    salq    $3, %rcx
    addq    %rax, %rcx
    movsd   %xmm0, (%rcx)

    incq    %rcx
    jmp     .Lmid_G

.Lnext_i_G:
    incq    %rax
    jmp     .Louter_G

.Lend_compute_G:
    /* Restore callee-saved registers */
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
