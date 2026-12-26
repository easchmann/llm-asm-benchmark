/*
 * mm3: G = (A x B) x (C x D)  where matrices are row-major.
 *   E(ni x nj) = A(ni x nk) * B(nk x nj)
 *   F(nj x nl) = C(nj x nm) * D(nm x nl)
 *   G(ni x nl) = E(ni x nj) * F(nj x nl)
 *
 * Register blocked (2 rows x 16 columns, AVX2, 4 doubles/vector):
 *   GEMM  uses  ymm0..ymm7 accumulators, ymm8/ymm9 broadcasts,
 *   ymm10..ymm13 loaded Q vectors, ymm15 column mask for the tail.
 */

    .text
    .globl  mm3
    .type   mm3, @function

/* ------------------------------------------------------------------ *
 * MASKTAB: 32-byte masks used by the 1...3 column remainder block.
 *          Lane i is all-ones iff i < r.
 * ------------------------------------------------------------------ */
    .section .rodata
    .align 32
masktab:
    .quad   -1,  0,  0,  0          /* r = 1 */
    .quad   -1, -1,  0,  0          /* r = 2 */
    .quad   -1, -1, -1,  0          /* r = 3 */
    .quad   -1, -1, -1, -1          /* r = 4 */
    .text

/* ------------------------------------------------------------------ *
 * KERNEL NVEC, NR, MASKD
 *   Accumulate a strip of NVEC*4 output columns for NR (1 or 2) rows.
 *
 *   in : r10 = ptr to P[row0][0], r11 = ptr to P[row1][0] (if NR == 2)
 *        r14 = ptr to Q[0][j], rsi = Q/R row stride, r13 = K
 *        ymm15 = mask (only if MASKD)
 *   out: result written to (%r8) (row 0) and (%r9) (row 1).
 * ------------------------------------------------------------------ */
.macro KERNEL NVEC, NR, MASKD
    vpxor   %ymm0, %ymm0, %ymm0
    .if \NVEC == 4
        vpxor %ymm1, %ymm1, %ymm1
        vpxor %ymm2, %ymm2, %ymm2
        vpxor %ymm3, %ymm3, %ymm3
    .endif
    .if \NR == 2
        vpxor %ymm4, %ymm4, %ymm4
        .if \NVEC == 4
            vpxor %ymm5, %ymm5, %ymm5
            vpxor %ymm6, %ymm6, %ymm6
            vpxor %ymm7, %ymm7, %ymm7
        .endif
    .endif
    movq    %r13, %rax
9:
    .if \MASKD
        vmaskmovpd (%r14), %ymm15, %ymm10
        .if \NVEC == 4
            vmaskmovpd 32(%r14), %ymm15, %ymm11
            vmaskmovpd 64(%r14), %ymm15, %ymm12
            vmaskmovpd 96(%r14), %ymm15, %ymm13
        .endif
    .else
        vmovupd (%r14), %ymm10
        .if \NVEC == 4
            vmovupd 32(%r14), %ymm11
            vmovupd 64(%r14), %ymm12
            vmovupd 96(%r14), %ymm13
        .endif
    .endif
    vbroadcastsd (%r10), %ymm8
    .if \NR == 2
        vbroadcastsd (%r11), %ymm9
    .endif
    vfmadd231pd %ymm10, %ymm8, %ymm0
    .if \NVEC == 4
        vfmadd231pd %ymm11, %ymm8, %ymm1
        vfmadd231pd %ymm12, %ymm8, %ymm2
        vfmadd231pd %ymm13, %ymm8, %ymm3
    .endif
    .if \NR == 2
        vfmadd231pd %ymm10, %ymm9, %ymm4
        .if \NVEC == 4
            vfmadd231pd %ymm11, %ymm9, %ymm5
            vfmadd231pd %ymm12, %ymm9, %ymm6
            vfmadd231pd %ymm13, %ymm9, %ymm7
        .endif
    .endif
    addq    $8, %r10
    .if \NR == 2
        addq $8, %r11
    .endif
    addq    %rsi, %r14
    decq    %rax
    jnz     9b

    /* store the strip */
    .if \MASKD
        vmaskmovpd %ymm0, %ymm15, (%r8)
        .if \NVEC == 4
            vmaskmovpd %ymm1, %ymm15, 32(%r8)
            vmaskmovpd %ymm2, %ymm15, 64(%r8)
            vmaskmovpd %ymm3, %ymm15, 96(%r8)
        .endif
        .if \NR == 2
            vmaskmovpd %ymm4, %ymm15, (%r9)
            .if \NVEC == 4
                vmaskmovpd %ymm5, %ymm15, 32(%r9)
                vmaskmovpd %ymm6, %ymm15, 64(%r9)
                vmaskmovpd %ymm7, %ymm15, 96(%r9)
            .endif
        .endif
    .else
        vmovupd %ymm0, (%r8)
        .if \NVEC == 4
            vmovupd %ymm1, 32(%r8)
            vmovupd %ymm2, 64(%r8)
            vmovupd %ymm3, 96(%r8)
        .endif
        .if \NR == 2
            vmovupd %ymm4, (%r9)
            .if \NVEC == 4
                vmovupd %ymm5, 32(%r9)
                vmovupd %ymm6, 64(%r9)
                vmovupd %ymm7, 96(%r9)
            .endif
        .endif
    .endif
.endm

/* ------------------------------------------------------------------ *
 * ROWS POFF, NVEC, MASKD
 *   Walk all rows of the matrix for the current column strip.
 *   in : %rdx = byte offset of the current column strip in Q and R
 *        %rbx = Q base, %rbp = R base, %r12 = m, %r13 = K,
 *        %rdi = P row stride, %rsi = Q/R row stride
 *        POFF = stack offset of the P base pointer
 *   The P base is reloaded from the stack on every entry.
 * ------------------------------------------------------------------ */
.macro ROWS POFF, NVEC, MASKD
    movq    \POFF(%rsp), %r15       /* P run pointer = P base      */
    movq    %r12, %r9               /* rows remaining             */
    leaq    (%rbp,%rdx), %r8        /* R run pointer = R + j       */
1:
    cmpq    $2, %r9
    jb      2f
    /* ---- two rows ---- */
    movq    %r15, %r10              /* p0 = P[i][0]               */
    leaq    (%r15,%rdi), %r11       /* p1 = P[i+1][0]             */
    leaq    (%rbx,%rdx), %r14       /* q  = Q[0][j]               */
    KERNEL  \NVEC, 2, \MASKD
    leaq    (%r15,%rdi,2), %r15     /* P run += 2 * K * 8         */
    leaq    (%r8,%rsi,2), %r8       /* R run += 2 * n * 8         */
    subq    $2, %r9
    jmp     1b
2:
    testq   %r9, %r9
    jz      3f
    /* ---- one row ---- */
    movq    %r15, %r10
    leaq    (%rbx,%rdx), %r14
    KERNEL  \NVEC, 1, \MASKD
3:
.endm

/* ------------------------------------------------------------------ *
 * GEMM MOFF, KOFF, NOFF, POFF, QOFF, ROFF
 *   R = P * Q, with R, P, Q and the sizes taken from the stack frame.
 * ------------------------------------------------------------------ */
.macro GEMM MOFF, KOFF, NOFF, POFF, QOFF, ROFF
    movq    \MOFF(%rsp), %r12       /* m                           */
    movq    \KOFF(%rsp), %r13       /* k                           */
    movq    \KOFF(%rsp), %rdi
    shlq    $3, %rdi                /* P row stride = k * 8       */
    movq    \NOFF(%rsp), %rsi
    shlq    $3, %rsi                /* Q/R row stride = n * 8     */
    movq    \QOFF(%rsp), %rbx       /* Q base                     */
    movq    \ROFF(%rsp), %rbp       /* R base                     */
    movq    \NOFF(%rsp), %rcx       /* columns remaining          */
    xorl    %edx, %edx              /* byte offset of the strip   */

    /* ---- 16 column strips ------------------------------------- */
4:
    cmpq    $16, %rcx
    jb      5f
    ROWS    \POFF, 4, 0
    addq    $128, %rdx
    subq    $16, %rcx
    jmp     4b
    /* ---- 4 column strips -------------------------------------- */
5:
    cmpq    $4, %rcx
    jb      6f
    ROWS    \POFF, 1, 0
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     5b
    /* ---- remaining 1..3 columns (masked) ----------------------- */
6:
    testq   %rcx, %rcx
    jz      7f
    decq    %rcx
    shlq    $5, %rcx
    leaq    masktab(%rip), %rax
    vmovdqa (%rax,%rcx), %ymm15
    ROWS    \POFF, 1, 1
7:
.endm

/* ------------------------------------------------------------------ */
mm3:
    subq    $48, %rsp
    movq    %rdi, 0(%rsp)           /* ni                           */
    movq    %rsi, 8(%rsp)           /* nj                           */
    movq    %rdx, 16(%rsp)          /* nk                           */
    movq    %rcx, 24(%rsp)          /* nl                           */
    movq    %r8,  32(%rsp)          /* nm                           */
    movq    %r9,  40(%rsp)          /* E                            */
    /* stack args (A,B,F,C,D,G) live at 56,64,72,80,88,96 (%rsp) */

    /* E = A * B */
    GEMM    0, 16, 8, 56, 64, 40

    /* F = C * D */
    GEMM    8, 32, 24, 80, 88, 72

    /* G = E * F */
    GEMM    0, 8, 24, 40, 72, 96

    addq    $48, %rsp
    ret
    .size   mm3, .-mm3
