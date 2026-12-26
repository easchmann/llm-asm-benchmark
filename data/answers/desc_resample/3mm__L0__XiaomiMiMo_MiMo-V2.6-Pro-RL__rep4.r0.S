/*
 * mm3(long ni, long nj, long nk, long nl, long nm,
 *     double *E, const double *A, const double *B,
 *     double *F, const double *C, const double *D, double *G)
 *
 *   E = A(ni x nk) * B(nk x nj)      (scratch)
 *   F = C(nj x nm) * D(nm x nl)      (scratch)
 *   G = E(ni x nj) * F(nj x nl)      (output)
 *
 * All matrices are row-major: element (i,j) of a matrix with c columns is at
 * index i*c + j.
 *
 * Each of the three stages is executed as
 *
 *     O[i][j] = sum over k of A[i][k] * B[k][j]
 *
 * with the summation over k carried out in exactly the same order and with the
 * same rounding (separate multiply and add) as the scalar reference, so the
 * produced values are bit identical to the reference implementation.  The
 * column dimension (j) of the destination is processed with 256 bit AVX
 * registers (8 accumulators x 4 doubles = 32 columns per block), which makes
 * the j-loop of the reference fully vectorised.
 */

/* ---------------------------------------------------------------------
 * GEMM \A, \B, \O, \M, \K, \N
 *
 *   O (M x N) = A (M x K) * B (K x N),  all row major.
 *
 * \A, \B, \O  : registers holding the three base pointers
 * \M, \K, \N  : registers holding the three dimensions (all >= 1)
 *
 * Clobbers : rax, rcx, rdx, rsi, rdi, r10, r11, xmm/ymm 0..9
 * The six argument registers must not overlap with those.
 * ------------------------------------------------------------------- */
        .macro  GEMM  A, B, O, M, K, N

        movq    \A, %r11                /* r11 = &A[i][0]                    */
        movq    \O, %rdi                /* rdi = &O[i][0]                    */
        xorq    %r10, %r10              /* i = 0                             */

.Lgem_i\@:
        cmpq    \M, %r10
        jge     .Lgem_idone\@

        xorq    %rax, %rax              /* j = 0                             */

/* -------- 32 columns per block ----------------------------------- */
.Lgem_32\@:
        movq    \N, %rcx
        subq    %rax, %rcx              /* columns left                      */
        cmpq    $32, %rcx
        jb      .Lgem_4\@

        vxorpd  %ymm0, %ymm0, %ymm0     /* zero the 8 accumulators           */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        movq    %r11, %rcx              /* rcx = &A[i][k]                    */
        leaq    (\B, %rax, 8), %rdx     /* rdx = &B[k][j]                    */
        movq    \K, %rsi                /* k counter                         */

.Lgem_k32\@:
        testq   %rsi, %rsi
        jz      .Lgem_k32d\@

        vbroadcastsd (%rcx), %ymm8      /* a = A[i][k]                       */

        vmovupd 0(%rdx), %ymm9          /* B[k][j .. j+3]                    */
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm0, %ymm0

        vmovupd 32(%rdx), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1

        vmovupd 64(%rdx), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm2, %ymm2

        vmovupd 96(%rdx), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm3, %ymm3

        vmovupd 128(%rdx), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm4, %ymm4

        vmovupd 160(%rdx), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm5, %ymm5

        vmovupd 192(%rdx), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm6, %ymm6

        vmovupd 224(%rdx), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm7, %ymm7

        addq    $8, %rcx                /* next row of A                     */
        leaq    (%rdx, \N, 8), %rdx     /* next row of B                     */
        decq    %rsi
        jmp     .Lgem_k32\@

.Lgem_k32d\@:
        vmovupd %ymm0, 0(%rdi, %rax, 8) /* store O[i][j .. j+31]             */
        vmovupd %ymm1, 32(%rdi, %rax, 8)
        vmovupd %ymm2, 64(%rdi, %rax, 8)
        vmovupd %ymm3, 96(%rdi, %rax, 8)
        vmovupd %ymm4, 128(%rdi, %rax, 8)
        vmovupd %ymm5, 160(%rdi, %rax, 8)
        vmovupd %ymm6, 192(%rdi, %rax, 8)
        vmovupd %ymm7, 224(%rdi, %rax, 8)

        addq    $32, %rax
        jmp     .Lgem_32\@

/* -------- 4 columns per block ------------------------------------ */
.Lgem_4\@:
        movq    \N, %rcx
        subq    %rax, %rcx
        cmpq    $4, %rcx
        jb      .Lgem_sc\@

        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r11, %rcx
        leaq    (\B, %rax, 8), %rdx
        movq    \K, %rsi

.Lgem_k4\@:
        testq   %rsi, %rsi
        jz      .Lgem_k4d\@

        vbroadcastsd (%rcx), %ymm8
        vmovupd 0(%rdx), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm0, %ymm0

        addq    $8, %rcx
        leaq    (%rdx, \N, 8), %rdx
        decq    %rsi
        jmp     .Lgem_k4\@

.Lgem_k4d\@:
        vmovupd %ymm0, 0(%rdi, %rax, 8)
        addq    $4, %rax
        jmp     .Lgem_4\@

/* -------- scalar tail -------------------------------------------- */
.Lgem_sc\@:
        cmpq    \N, %rax
        jge     .Lgem_rowdone\@

        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r11, %rcx
        leaq    (\B, %rax, 8), %rdx
        movq    \K, %rsi

.Lgem_ks\@:
        testq   %rsi, %rsi
        jz      .Lgem_ksd\@

        vmovsd  (%rcx), %xmm8           /* a = A[i][k]                       */
        vmulsd  (%rdx), %xmm8, %xmm8    /* a * B[k][j]                       */
        vaddsd  %xmm8, %xmm0, %xmm0     /* sum += product                    */

        addq    $8, %rcx
        leaq    (%rdx, \N, 8), %rdx
        decq    %rsi
        jmp     .Lgem_ks\@

.Lgem_ksd\@:
        vmovsd  %xmm0, 0(%rdi, %rax, 8)
        incq    %rax
        jmp     .Lgem_sc\@

/* -------- next row ----------------------------------------------- */
.Lgem_rowdone\@:
        leaq    (%r11, \K, 8), %r11     /* next row of A                     */
        leaq    (%rdi, \N, 8), %rdi     /* next row of O                     */
        incq    %r10
        jmp     .Lgem_i\@

.Lgem_idone\@:
        .endm

/* ================================================================== */

        .text
        .globl  mm3
        .type   mm3, @function

mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0x68, %rsp             /* 6 pushes + 0x68 = 0x98             */

        /* save every argument into a local slot:
         *   0x00 ni  0x08 nj  0x10 nk  0x18 nl  0x20 nm  0x28 E
         *   0x30 A   0x38 B   0x40 F   0x48 C   0x50 D   0x58 G
         */
        movq    %rdi, 0x00(%rsp)        /* ni                               */
        movq    %rsi, 0x08(%rsp)        /* nj                               */
        movq    %rdx, 0x10(%rsp)        /* nk                               */
        movq    %rcx, 0x18(%rsp)        /* nl                               */
        movq    %r8,  0x20(%rsp)        /* nm                               */
        movq    %r9,  0x28(%rsp)        /* E                                */
        movq    0xA0(%rsp), %rax        /* A  (7th argument)                */
        movq    %rax, 0x30(%rsp)
        movq    0xA8(%rsp), %rax        /* B                                */
        movq    %rax, 0x38(%rsp)
        movq    0xB0(%rsp), %rax        /* F                                */
        movq    %rax, 0x40(%rsp)
        movq    0xB8(%rsp), %rax        /* C                                */
        movq    %rax, 0x48(%rsp)
        movq    0xC0(%rsp), %rax        /* D                                */
        movq    %rax, 0x50(%rsp)
        movq    0xC8(%rsp), %rax        /* G                                */
        movq    %rax, 0x58(%rsp)

        /* ---------------- E = A * B : (ni x nk) * (nk x nj) ---------- */
        movq    0x30(%rsp), %r8         /* A : ni x nk                      */
        movq    0x38(%rsp), %r9         /* B : nk x nj                      */
        movq    0x28(%rsp), %rbx        /* E : ni x nj  (out)               */
        movq    0x00(%rsp), %rbp        /* M = ni                           */
        movq    0x10(%rsp), %r12        /* K = nk                           */
        movq    0x08(%rsp), %r13        /* N = nj                           */
        GEMM    %r8, %r9, %rbx, %rbp, %r12, %r13

        /* ---------------- F = C * D : (nj x nm) * (nm x nl) ---------- */
        movq    0x48(%rsp), %r8         /* C : nj x nm                      */
        movq    0x50(%rsp), %r9         /* D : nm x nl                      */
        movq    0x40(%rsp), %rbx        /* F : nj x nl  (out)               */
        movq    0x08(%rsp), %rbp        /* M = nj                           */
        movq    0x20(%rsp), %r12        /* K = nm                           */
        movq    0x18(%rsp), %r13        /* N = nl                           */
        GEMM    %r8, %r9, %rbx, %rbp, %r12, %r13

        /* ---------------- G = E * F : (ni x nj) * (nj x nl) ---------- */
        movq    0x28(%rsp), %r8         /* E : ni x nj                      */
        movq    0x40(%rsp), %r9         /* F : nj x nl                      */
        movq    0x58(%rsp), %rbx        /* G : ni x nl  (out)               */
        movq    0x00(%rsp), %rbp        /* M = ni                           */
        movq    0x08(%rsp), %r12        /* K = nj                           */
        movq    0x18(%rsp), %r13        /* N = nl                           */
        GEMM    %r8, %r9, %rbx, %rbp, %r12, %r13

        vzeroupper

        addq    $0x68, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
