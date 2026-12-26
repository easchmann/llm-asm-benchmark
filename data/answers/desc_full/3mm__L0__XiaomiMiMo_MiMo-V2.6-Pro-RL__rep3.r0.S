/*
 * mm3.S
 *
 *   void mm3(long ni, long nj, long nk, long nl, long nm,
 *            double *E, const double *A, const double *B,
 *            double *F, const double *C, const double *D, double *G);
 *
 *   E = A * B      (ni x nk) * (nk x nj) -> (ni x nj)
 *   F = C * D      (nj x nm) * (nm x nl) -> (nj x nl)
 *   G = E * F      (ni x nj) * (nj x nl) -> (ni x nl)
 *
 * GNU as, AT&T syntax, x86-64 System V ABI.  AVX/AVX2 only (no FMA, no AVX-512).
 *
 * All products are evaluated as rank-1 updates of whole rows:
 *
 *      for each row i of X:
 *          Z[i] = 0
 *          for each k:   Z[i] += X[i][k] * Y[k]
 *
 * Everything (X, Y, Z) is therefore streamed in row-major order.  Rows of Z
 * are processed in blocks of 4 so that each row of Y is read once for four
 * rows of Z; the last 1..3 rows use the single-row path.  The inner column
 * loop is vectorised with ymm registers (4 doubles) plus an SSE2 scalar tail,
 * and the accumulation order (k increasing) is identical to the reference C
 * code.  No external calls are made.
 */

        .text

/*
 * MMUL X, Y, Z, MR, KR, NR
 *   X  : address of base of the (m x kdim) matrix X
 *   Y  : address of base of the (kdim x n) matrix Y
 *   Z  : address of base of the (m x n) matrix Z   (overwritten, row-major)
 *   MR : address of m     (number of rows of X and Z)
 *   KR : address of kdim  (inner dimension)
 *   NR : address of n     (number of columns of Y and Z)
 *
 * Frame scratch used by the macro:
 *   0x60 X row cursor, 0x68 Y base, 0x70 Z row cursor, 0x78 kdim,
 *   0x80 n, 0x88 rows left, 0x90 8*kdim, 0x98 32*kdim,
 *   0xa0 8*n, 0xa8 32*n, 0xb0 n/4, 0xb8 n%4
 */
        .macro  MMUL X, Y, Z, MR, KR, NR

        movq    \X, %rax
        movq    %rax, 0x60(%rsp)                /* X row cursor      */
        movq    \Y, %rax
        movq    %rax, 0x68(%rsp)                /* Y base            */
        movq    \Z, %rax
        movq    %rax, 0x70(%rsp)                /* Z row cursor      */
        movq    \KR, %rax
        movq    %rax, 0x78(%rsp)                /* kdim              */
        movq    \NR, %rax
        movq    %rax, 0x80(%rsp)                /* n                 */
        movq    \MR, %rax
        movq    %rax, 0x88(%rsp)                /* rows remaining    */
        movq    \NR, %rax
        shrq    $2, %rax
        movq    %rax, 0xb0(%rsp)                /* nvec  = n / 4     */
        movq    \NR, %rax
        andq    $3, %rax
        movq    %rax, 0xb8(%rsp)                /* ntail = n % 4     */
        movq    \NR, %rax
        movq    %rax, %rsi
        shlq    $3, %rsi
        movq    %rsi, 0xa0(%rsp)                /* 8*n  (row step)   */
        shlq    $2, %rsi
        movq    %rsi, 0xa8(%rsp)                /* 32*n (block step) */
        movq    \KR, %rax
        movq    %rax, %rsi
        shlq    $3, %rsi
        movq    %rsi, 0x90(%rsp)                /* 8*kdim            */
        shlq    $2, %rsi
        movq    %rsi, 0x98(%rsp)                /* 32*kdim           */

        /* ---------- blocks of four rows ---------- */
LMB\@:
        cmpq    $4, 0x88(%rsp)
        jl      LMR\@

        movq    0x60(%rsp), %r8                 /* X rows 0..3 */
        movq    0x90(%rsp), %rdx
        leaq    (%r8,%rdx), %r9
        leaq    (%r9,%rdx), %r10
        leaq    (%r10,%rdx), %r11
        movq    0x70(%rsp), %r12                /* Z rows 0..3 */
        movq    0xa0(%rsp), %rdx
        leaq    (%r12,%rdx), %r13
        leaq    (%r13,%rdx), %r14
        leaq    (%r14,%rdx), %r15

        /* zero the four rows of Z (rdi walks on to the next row) */
        xorq    %rax, %rax
        movq    %r12, %rdi
        movq    0x80(%rsp), %rcx
        rep     stosq
        movq    0x80(%rsp), %rcx
        rep     stosq
        movq    0x80(%rsp), %rcx
        rep     stosq
        movq    0x80(%rsp), %rcx
        rep     stosq

        movq    0x68(%rsp), %rdi                /* y = Y base   */
        xorq    %rsi, %rsi                      /* k = 0        */
LMK\@:
        vbroadcastsd (%r8),  %ymm1              /* a0..a3       */
        vbroadcastsd (%r9),  %ymm2
        vbroadcastsd (%r10), %ymm3
        vbroadcastsd (%r11), %ymm4

        movq    0xb0(%rsp), %rcx                /* nvec */
        xorq    %rdx, %rdx                      /* j    */
        testq   %rcx, %rcx
        jz      LMS\@
LMV\@:
        vmovupd (%rdi,%rdx,8), %ymm0            /* b[j..j+3]    */
        vmulpd  %ymm1, %ymm0, %ymm5
        vaddpd  (%r12,%rdx,8), %ymm5, %ymm5
        vmovupd %ymm5, (%r12,%rdx,8)
        vmulpd  %ymm2, %ymm0, %ymm5
        vaddpd  (%r13,%rdx,8), %ymm5, %ymm5
        vmovupd %ymm5, (%r13,%rdx,8)
        vmulpd  %ymm3, %ymm0, %ymm5
        vaddpd  (%r14,%rdx,8), %ymm5, %ymm5
        vmovupd %ymm5, (%r14,%rdx,8)
        vmulpd  %ymm4, %ymm0, %ymm5
        vaddpd  (%r15,%rdx,8), %ymm5, %ymm5
        vmovupd %ymm5, (%r15,%rdx,8)
        addq    $4, %rdx
        decq    %rcx
        jnz     LMV\@

LMS\@:                                          /* 0..3 scalar leftovers */
        movq    0xb8(%rsp), %rcx
        testq   %rcx, %rcx
        jz      LME\@
LMSC\@:
        vmovsd  (%rdi,%rdx,8), %xmm5
        vmulsd  %xmm5, %xmm1, %xmm0
        vaddsd  (%r12,%rdx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rdx,8)
        vmulsd  %xmm5, %xmm2, %xmm0
        vaddsd  (%r13,%rdx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rdx,8)
        vmulsd  %xmm5, %xmm3, %xmm0
        vaddsd  (%r14,%rdx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%rdx,8)
        vmulsd  %xmm5, %xmm4, %xmm0
        vaddsd  (%r15,%rdx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r15,%rdx,8)
        incq    %rdx
        decq    %rcx
        jnz     LMSC\@

LME\@:                                          /* next k */
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        addq    0xa0(%rsp), %rdi                /* y += n (elements) */
        addq    $1, %rsi
        cmpq    0x78(%rsp), %rsi
        jl      LMK\@

        movq    0x98(%rsp), %rax                /* next block of rows */
        addq    %rax, 0x60(%rsp)
        movq    0xa8(%rsp), %rax
        addq    %rax, 0x70(%rsp)
        subq    $4, 0x88(%rsp)
        jmp     LMB\@

        /* ---------- leftover rows, one row at a time ---------- */
LMR\@:
        cmpq    $1, 0x88(%rsp)
        jl      LMT\@
LMR1\@:
        movq    0x60(%rsp), %r8                 /* X row */
        movq    0x70(%rsp), %r12                /* Z row */
        xorq    %rax, %rax
        movq    %r12, %rdi
        movq    0x80(%rsp), %rcx
        rep     stosq                           /* zero Z row */

        movq    0x68(%rsp), %rdi                /* y = Y base */
        xorq    %rsi, %rsi                      /* k = 0      */
LMK1\@:
        vbroadcastsd (%r8), %ymm1

        movq    0xb0(%rsp), %rcx
        xorq    %rdx, %rdx
        testq   %rcx, %rcx
        jz      LMS1\@
LMV1\@:
        vmovupd (%rdi,%rdx,8), %ymm0
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  (%r12,%rdx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rdx,8)
        addq    $4, %rdx
        decq    %rcx
        jnz     LMV1\@

LMS1\@:
        movq    0xb8(%rsp), %rcx
        testq   %rcx, %rcx
        jz      LME1\@
LMSC1\@:
        vmovsd  (%rdi,%rdx,8), %xmm5
        vmulsd  %xmm5, %xmm1, %xmm0
        vaddsd  (%r12,%rdx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rdx,8)
        incq    %rdx
        decq    %rcx
        jnz     LMSC1\@

LME1\@:                                         /* next k */
        addq    $8, %r8
        addq    0xa0(%rsp), %rdi
        addq    $1, %rsi
        cmpq    0x78(%rsp), %rsi
        jl      LMK1\@

        movq    0x90(%rsp), %rax                /* next row */
        addq    %rax, 0x60(%rsp)
        movq    0xa0(%rsp), %rax
        addq    %rax, 0x70(%rsp)
        decq    0x88(%rsp)
        jnz     LMR1\@
LMT\@:
        .endm

        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $264, %rsp                      /* 16-byte aligned leaf frame */

        /*
         * Arguments 1..6 arrive in registers, arguments 7..12 sit at
         * entry_rsp + 8..48, i.e. at 320/328/336/344/352/360(%rsp) now.
         * Argument order: ni nj nk nl nm E | A B F C D G
         */
        movq    %rdi, 0x00(%rsp)                /* ni */
        movq    %rsi, 0x08(%rsp)                /* nj */
        movq    %rdx, 0x10(%rsp)                /* nk */
        movq    %rcx, 0x18(%rsp)                /* nl */
        movq    %r8,  0x20(%rsp)                /* nm */
        movq    %r9,  0x48(%rsp)                /* E  */
        movq    320(%rsp), %rax
        movq    %rax, 0x28(%rsp)                /* A  */
        movq    328(%rsp), %rax
        movq    %rax, 0x30(%rsp)                /* B  */
        movq    336(%rsp), %rax
        movq    %rax, 0x50(%rsp)                /* F  */
        movq    344(%rsp), %rax
        movq    %rax, 0x38(%rsp)                /* C  */
        movq    352(%rsp), %rax
        movq    %rax, 0x40(%rsp)                /* D  */
        movq    360(%rsp), %rax
        movq    %rax, 0x58(%rsp)                /* G  */

        /* ---------- E = A * B : (ni x nk) * (nk x nj) ---------- */
        MMUL    0x28(%rsp), 0x30(%rsp), 0x48(%rsp), 0x00(%rsp), 0x10(%rsp), 0x08(%rsp)

        /* ---------- F = C * D : (nj x nm) * (nm x nl) ---------- */
        MMUL    0x38(%rsp), 0x40(%rsp), 0x50(%rsp), 0x08(%rsp), 0x20(%rsp), 0x18(%rsp)

        /* ---------- G = E * F : (ni x nj) * (nj x nl) ---------- */
        MMUL    0x48(%rsp), 0x50(%rsp), 0x58(%rsp), 0x00(%rsp), 0x08(%rsp), 0x18(%rsp)

        vzeroupper
        addq    $264, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3
