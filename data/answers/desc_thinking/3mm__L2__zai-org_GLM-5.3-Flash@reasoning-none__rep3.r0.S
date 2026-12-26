/* ============================================================================
 * mm3.S  —  G = (A * B) * (C * D)
 *
 *   E (ni x nj)  holds A*B  (scratch)
 *   F (nj x nl)  holds C*D  (scratch)
 *   G (ni x nl)  = E * F    (result)
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.
 * Uses AVX only (no AVX-512, no FMA3, no external calls).
 *
 * Register mapping at entry:
 *   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
 *   stack: 16(%rbp)=A  24(%rbp)=B  32(%rbp)=F  40(%rbp)=C
 *          48(%rbp)=D  56(%rbp)=G
 * ==========================================================================*/

    .text
    .globl mm3
    .type  mm3, @function
    .p2align 4

/*
 * MATMUL macro: PC(M x N) = PA(M x K) * PB(K x N), all row-major.
 *
 * The macro body receives its arguments through stack slots so that the
 * six parameters never occupy scarce registers:
 *     0(%rsp)=M    8(%rsp)=N   16(%rsp)=K
 *    24(%rsp)=PA  32(%rsp)=PB 40(%rsp)=PC
 *
 * Kernel shape (row-wise saxpy):
 *   for each row i of PC:
 *      first sweep l=0 :  PCrow[j]  = PA[i][0] * PBrow[j]   (overwrite)
 *      sweeps  l>=1    :  PCrow[j] += PA[i][l] * PBrow[j]   (accumulate)
 * Overwriting on the first sweep means the destination never has to be
 * pre-zeroed (E, F and G all start with undefined contents).
 *
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0-3 / ymm0-3.
 * Does not touch rbx, r12-r15, rbp.
 * Numeric local labels (1:,2:,...) are self-contained within each expansion.
 */
.macro MATMUL
    movq    0(%rsp), %r10            /* rows remaining                     */
    movq    24(%rsp), %rdi           /* PA (walks down A, 8 bytes/element) */
    movq    40(%rsp), %r8            /* PC (walks down C, one row/iter)    */
    movq    8(%rsp), %r11
    shlq    $3, %r11                 /* r11 = 8*N  (row stride in bytes)   */
1:                                   /* ---------------- row loop --------- */
    movq    32(%rsp), %rsi           /* current B row base (reset / row)   */
    movq    16(%rsp), %rcx           /* l counter = K                      */
    vbroadcastsd (%rdi), %ymm0       /* ax = PA[i][0] in all 4 lanes       */
    movq    %rsi, %r9
    movq    %r8, %rdx
    movq    8(%rsp), %rax            /* N                                  */
    /* --- first sweep: C row = ax * B row (plain overwrite) --- */
2:
    cmpq    $4, %rax
    jl      3f
    vmulpd  (%r9), %ymm0, %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $32, %r9
    addq    $32, %rdx
    subq    $4, %rax
    jmp     2b
3:
    testq   $2, %rax
    jz      4f
    vmulpd  (%r9), %xmm0, %xmm2
    vmovupd %xmm2, (%rdx)
    addq    $16, %r9
    addq    $16, %rdx
4:
    testq   $1, %rax
    jz      5f
    vmulsd  (%r9), %xmm0, %xmm2
    vmovsd  %xmm2, (%rdx)
5:
    addq    $8, %rdi                 /* next element of A row              */
    addq    %r11, %rsi               /* next row of B                      */
    decq    %rcx
    jz      8f                       /* K == 1 : row finished              */
    /* --- remaining K-1 sweeps: C row += ax * B row --- */
6:
    vbroadcastsd (%rdi), %ymm0
    movq    %rsi, %r9
    movq    %r8, %rdx
    movq    8(%rsp), %rax
2:
    cmpq    $4, %rax
    jl      3f
    vmovupd (%rdx), %ymm2
    vmulpd  (%r9), %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $32, %r9
    addq    $32, %rdx
    subq    $4, %rax
    jmp     2b
3:
    testq   $2, %rax
    jz      4f
    vmovupd (%rdx), %xmm2
    vmulpd  (%r9), %xmm0, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vmovupd %xmm2, (%rdx)
    addq    $16, %r9
    addq    $16, %rdx
4:
    testq   $1, %rax
    jz      5f
    vmovsd  (%rdx), %xmm2
    vmulsd  (%r9), %xmm0, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
5:
    addq    $8, %rdi
    addq    %r11, %rsi
    decq    %rcx
    jnz     6b
8:
    addq    %r11, %r8                /* next row of C                      */
    decq    %r10
    jnz     1b
.endm

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 */
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $72, %rsp                /* local slots (rsp 16-byte aligned)  */

    /* stash everything that must survive the three products */
    movq    %rdi, %rbx               /* ni                                 */
    movq    %rsi, %r12               /* nj                                 */
    movq    %rcx, %r13               /* nl                                 */
    movq    %r9,  %r14               /* E                                  */
    movq    32(%rbp), %r15           /* F                                  */
    movq    %r8,  56(%rsp)           /* nm                                 */
    movq    56(%rbp), %rax           /* G                                  */
    movq    %rax, 64(%rsp)

    /* ---------------- E = A * B :  ni x nj, depth nk ---------------- */
    movq    %rbx, 0(%rsp)            /* M                                  */
    movq    %r12, 8(%rsp)            /* N                                  */
    movq    %rdx, 16(%rsp)           /* K = nk (rdx still holds it)        */
    movq    16(%rbp), %rax           /* A                                  */
    movq    %rax, 24(%rsp)
    movq    24(%rbp), %rax           /* B                                  */
    movq    %rax, 32(%rsp)
    movq    %r14, 40(%rsp)           /* E                                  */
    MATMUL

    /* ---------------- F = C * D :  nj x nl, depth nm ---------------- */
    movq    %r12, 0(%rsp)            /* M                                  */
    movq    %r13, 8(%rsp)            /* N                                  */
    movq    56(%rsp), %rax           /* K = nm                             */
    movq    %rax, 16(%rsp)
    movq    40(%rbp), %rax           /* C                                  */
    movq    %rax, 24(%rsp)
    movq    48(%rbp), %rax           /* D                                  */
    movq    %rax, 32(%rsp)
    movq    %r15, 40(%rsp)           /* F                                  */
    MATMUL

    /* ---------------- G = E * F :  ni x nl, depth nj ---------------- */
    movq    %rbx, 0(%rsp)            /* M                                  */
    movq    %r13, 8(%rsp)            /* N                                  */
    movq    %r12, 16(%rsp)           /* K = nj                             */
    movq    %r14, 24(%rsp)           /* E                                  */
    movq    %r15, 32(%rsp)           /* F                                  */
    movq    64(%rsp), %rax           /* G                                  */
    movq    %rax, 40(%rsp)
    MATMUL

    vzeroupper
    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
