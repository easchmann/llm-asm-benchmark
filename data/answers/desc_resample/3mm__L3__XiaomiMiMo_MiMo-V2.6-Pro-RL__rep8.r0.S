/*
 * mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
 *
 *      E = A * B      A: ni x nk , B: nk x nj , E: ni x nj
 *      F = C * D      C: nj x nm , D: nm x nl , F: nj x nl
 *      G = E * F      G: ni x nl
 *
 * All matrices are row-major.  E and F are scratch.
 *
 * A single tiled kernel (4 rows x 8 columns, AVX2, no FMA, no AVX-512)
 * is used for all three products; left-over rows/columns are computed with a
 * scalar k-loop.  Summation order over k is identical to a naive loop, so the
 * results are bit-identical to a plain reference implementation.
 */

        .globl  mm3

/*
 * ---------------------------------------------------------------
 * gemm:  Y(ny x nr) = L(ny x nk2) * R(nk2 x nr)
 *
 * in:  rdi = ny, rsi = nr, rdx = nk2, rcx = Y, r8 = L, r9 = R
 * clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, all xmm/ymm
 * ---------------------------------------------------------------
 */
        .macro  gemm
        subq    $192, %rsp

        movq    %rdi,   0(%rsp)                 /* ny              */
        movq    %rsi,   8(%rsp)                 /* nr              */
        movq    %rdx,  16(%rsp)                 /* nk2             */
        movq    %rcx,  24(%rsp)                 /* Y               */
        movq    %r8,   32(%rsp)                 /* L               */
        movq    %r9,   40(%rsp)                 /* R               */

        movq    %rsi, %rax
        shlq    $3, %rax
        movq    %rax, 144(%rsp)                 /* nr8 = 8*nr      */
        movq    %rdx, %rax
        shlq    $3, %rax
        movq    %rax, 152(%rsp)                 /* nk8 = 8*nk2     */

        movq    %rdi, %rax
        andq    $-4, %rax
        movq    %rax, 48(%rsp)                  /* nyq = ny & ~3   */
        movq    %rsi, %rax
        andq    $-8, %rax
        movq    %rax, 56(%rsp)                  /* nrq = nr & ~7   */

        /* ================= vector part: rows in blocks of 4 ===== */
        xorl    %eax, %eax                      /* ii = 0          */
.Lii\@:
        cmpq    48(%rsp), %rax
        jae     .Lvecend\@
        movq    %rax, 64(%rsp)                  /* save ii         */

        /* base pointers of the four output rows */
        movq    %rax, %rcx
        imulq   144(%rsp), %rcx                 /* ii * nr8        */
        addq    24(%rsp), %rcx
        movq    %rcx, 80(%rsp)
        addq    144(%rsp), %rcx
        movq    %rcx, 88(%rsp)
        addq    144(%rsp), %rcx
        movq    %rcx, 96(%rsp)
        addq    144(%rsp), %rcx
        movq    %rcx, 104(%rsp)

        /* base pointers of the four rows of the left factor */
        movq    64(%rsp), %rcx
        imulq   152(%rsp), %rcx                 /* ii * nk8        */
        addq    32(%rsp), %rcx
        movq    %rcx, 112(%rsp)
        addq    152(%rsp), %rcx
        movq    %rcx, 120(%rsp)
        addq    152(%rsp), %rcx
        movq    %rcx, 128(%rsp)
        addq    152(%rsp), %rcx
        movq    %rcx, 136(%rsp)

        /* --------- columns in blocks of 8 --------- */
        xorl    %eax, %eax                      /* jj = 0          */
.Ljj\@:
        cmpq    56(%rsp), %rax
        jae     .Ljjend\@
        movq    %rax, 72(%rsp)                  /* save jj         */

        movq    112(%rsp), %rcx                 /* L row 0, k=0    */
        movq    120(%rsp), %rdx                 /* L row 1, k=0    */
        movq    128(%rsp), %r8                  /* L row 2, k=0    */
        movq    136(%rsp), %r9                  /* L row 3, k=0    */

        movq    80(%rsp), %rsi
        leaq    (%rsi,%rax,8), %rsi             /* Y + (ii*nr+jj)*8 */
        movq    40(%rsp), %r10
        leaq    (%r10,%rax,8), %r10             /* R + jj*8        */

        movq    144(%rsp), %rdi                 /* nr8 (row stride) */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        movq    16(%rsp), %rax                  /* nk2 (countdown) */
.Lkk\@:
        vmovupd (%r10), %ymm8                   /* R[k][jj..jj+4]  */
        vmovupd 32(%r10), %ymm9                 /* R[k][jj+4..jj+8)*/

        vbroadcastsd (%rcx), %ymm10             /* L[i0][k]        */
        vmulpd  %ymm10, %ymm8, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        vmulpd  %ymm10, %ymm9, %ymm11
        vaddpd  %ymm11, %ymm1, %ymm1

        vbroadcastsd (%rdx), %ymm10             /* L[i1][k]        */
        vmulpd  %ymm10, %ymm8, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vmulpd  %ymm10, %ymm9, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3

        vbroadcastsd (%r8), %ymm10              /* L[i2][k]        */
        vmulpd  %ymm10, %ymm8, %ymm11
        vaddpd  %ymm11, %ymm4, %ymm4
        vmulpd  %ymm10, %ymm9, %ymm11
        vaddpd  %ymm11, %ymm5, %ymm5

        vbroadcastsd (%r9), %ymm10              /* L[i3][k]        */
        vmulpd  %ymm10, %ymm8, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6
        vmulpd  %ymm10, %ymm9, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7

        addq    $8, %rcx
        addq    $8, %rdx
        addq    $8, %r8
        addq    $8, %r9
        addq    %rdi, %r10                      /* next row of R   */
        decq    %rax
        jnz     .Lkk\@

        /* write back the 4 x 8 micro-tile */
        vmovupd %ymm0, (%rsi)
        vmovupd %ymm1, 32(%rsi)
        leaq    (%rsi,%rdi), %r11
        vmovupd %ymm2, (%r11)
        vmovupd %ymm3, 32(%r11)
        leaq    (%r11,%rdi), %r11
        vmovupd %ymm4, (%r11)
        vmovupd %ymm5, 32(%r11)
        leaq    (%r11,%rdi), %r11
        vmovupd %ymm6, (%r11)
        vmovupd %ymm7, 32(%r11)

        movq    72(%rsp), %rax                  /* jj              */
        addq    $8, %rax
        jmp     .Ljj\@

.Ljjend\@:
        movq    64(%rsp), %rax
        addq    $4, %rax
        jmp     .Lii\@

.Lvecend\@:

        /* ===== leftover rows: nyq..ny-1, all columns ========== */
        movq    48(%rsp), %rax                  /* i = nyq         */
.Lsri\@:
        cmpq    0(%rsp), %rax                   /* vs ny           */
        jae     .Lsrend\@
        movq    %rax, 64(%rsp)

        movq    %rax, %rsi
        imulq   144(%rsp), %rsi
        addq    24(%rsp), %rsi                  /* yrow = Y + i*nr8 */
        movq    %rax, %rcx
        imulq   152(%rsp), %rcx
        addq    32(%rsp), %rcx                  /* lrow = L + i*nk8 */

        xorl    %r8d, %r8d                      /* j = 0           */
.Lsrj\@:
        cmpq    8(%rsp), %r8                    /* vs nr           */
        jae     .Lsrinext\@

        movq    %rcx, %rdx                      /* lp = lrow       */
        movq    40(%rsp), %r9
        leaq    (%r9,%r8,8), %r9                /* rp = R + j*8    */
        movq    16(%rsp), %r10                  /* cnt = nk2       */
        vxorpd  %xmm1, %xmm1, %xmm1
.Lsrk\@:
        vmovsd  (%rdx), %xmm0
        vmulsd  (%r9), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm1, %xmm1
        addq    $8, %rdx
        addq    144(%rsp), %r9                  /* rp += nr8       */
        decq    %r10
        jnz     .Lsrk\@

        vmovsd  %xmm1, (%rsi,%r8,8)
        incq    %r8
        jmp     .Lsrj\@

.Lsrinext\@:
        movq    64(%rsp), %rax
        incq    %rax
        jmp     .Lsri\@

.Lsrend\@:

        /* ===== leftover columns: rows 0..nyq-1, cols nrq..nr-1 === */
        xorl    %eax, %eax                      /* i = 0           */
.Lsci\@:
        cmpq    48(%rsp), %rax                  /* vs nyq          */
        jae     .Lscend\@
        movq    %rax, 64(%rsp)

        movq    %rax, %rsi
        imulq   144(%rsp), %rsi
        addq    24(%rsp), %rsi                  /* yrow            */
        movq    %rax, %rcx
        imulq   152(%rsp), %rcx
        addq    32(%rsp), %rcx                  /* lrow            */

        movq    56(%rsp), %r8                   /* j = nrq         */
.Lscj\@:
        cmpq    8(%rsp), %r8                    /* vs nr           */
        jae     .Lscinext\@

        movq    %rcx, %rdx
        movq    40(%rsp), %r9
        leaq    (%r9,%r8,8), %r9                /* rp = R + j*8    */
        movq    16(%rsp), %r10
        vxorpd  %xmm1, %xmm1, %xmm1
.Lsck\@:
        vmovsd  (%rdx), %xmm0
        vmulsd  (%r9), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm1, %xmm1
        addq    $8, %rdx
        addq    144(%rsp), %r9
        decq    %r10
        jnz     .Lsck\@

        vmovsd  %xmm1, (%rsi,%r8,8)
        incq    %r8
        jmp     .Lscj\@

.Lscinext\@:
        movq    64(%rsp), %rax
        incq    %rax
        jmp     .Lsci\@

.Lscend\@:
        addq    $192, %rsp
        .endm

/* =============================================================== */

        .text
        .p2align 4
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* ni          */
        movq    %rsi, %r13              /* nj          */
        movq    %rdx, %r14              /* nk          */
        movq    %rcx, %r15              /* nl          */
        movq    %r8,  %rbx              /* nm          */
        movq    %r9,  %rbp              /* E           */

        /* stack args after the 6 pushes: */
        /* 56=A 64=B 72=F 80=C 88=D 96=G */

        /* ---------------- E = A * B (ni x nj) ---------------- */
        movq    %r12, %rdi              /* ny  = ni    */
        movq    %r13, %rsi              /* nr  = nj    */
        movq    %r14, %rdx              /* nk2 = nk    */
        movq    %rbp, %rcx              /* Y   = E     */
        movq    56(%rsp), %r8           /* L   = A     */
        movq    64(%rsp), %r9           /* R   = B     */
        gemm

        /* ---------------- F = C * D (nj x nl) ---------------- */
        movq    %r13, %rdi              /* ny  = nj    */
        movq    %r15, %rsi              /* nr  = nl    */
        movq    %rbx, %rdx              /* nk2 = nm    */
        movq    72(%rsp), %rcx          /* Y   = F     */
        movq    80(%rsp), %r8           /* L   = C     */
        movq    88(%rsp), %r9           /* R   = D     */
        gemm

        /* ---------------- G = E * F (ni x nl) ---------------- */
        movq    %r12, %rdi              /* ny  = ni    */
        movq    %r15, %rsi              /* nr  = nl    */
        movq    %r13, %rdx              /* nk2 = nj    */
        movq    96(%rsp), %rcx          /* Y   = G     */
        movq    %rbp, %r8               /* L   = E     */
        movq    72(%rsp), %r9           /* R   = F     */
        gemm

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3
