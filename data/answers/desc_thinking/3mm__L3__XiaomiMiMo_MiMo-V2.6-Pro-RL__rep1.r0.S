/* mm3 :  G = (A*B) * (C*D)
 *
 *   A : ni x nk      B : nk x nj      C : nj x nm      D : nm x nl
 *   E : ni x nj  (scratch - used for A*B)
 *   F : nj x nl  (scratch - used for C*D)
 *   G : ni x nl  (output  - receives E*F)
 *
 * All matrices are stored row-major (element (i,j) of a c-column matrix is
 * at index i*c + j).  Everything is computed with plain AVX (256-bit) code,
 * no AVX-512 and no AMB (no calls at all are made).
 *
 * The three products have the same access pattern:
 *
 *      Z(rows x cols) += X(rows x inner)[i,k] * Y(inner x cols)[k,*]
 *
 * so one routine (macro "mmul") performs all of them.  For every output row
 * the row of Y is streamed through cache while 4 ymm accumulators hold 16
 * consecutive output columns, therefore the output row is written only once
 * (much better than load/modify/store per inner iteration).  The columns that
 * do not form a whole 16 column block are handled by a 4-wide (1 accumulator)
 * loop and, for the last columns (at most three of them), by scalar dot
 * products.  No element is ever read or written outside its array.
 */

    .text

/* ---------------------------------------------------------------------
 * mmul rows, inner, cols, Xp, Yp, Zp
 *
 *   Zp( rows x cols ) = Xp( rows x inner ) * Yp( inner x cols )
 *
 *   rows, inner, cols : 64-bit registers holding the three dimensions
 *   Xp, Yp, Zp        : 64-bit registers holding the matrix pointers
 *
 *   clobbers rax, rcx, rdx, r8-r11 and all xmm/ymm registers,
 *   plus the scratch slots 56(%rsp) and 64(%rsp).  The parameter
 *   registers are left untouched.
 * --------------------------------------------------------------------- */

    .macro mmul rows, inner, cols, Xp, Yp, Zp

        xorl    %eax, %eax                 /* i = 0                             */

.Lmrow\@:
        cmpq    \rows, %rax
        jae     .Lmend\@

        movq    %rax, 56(%rsp)             /* save i                            */

        /* z_row = Zp + i*cols ,  x_row = Xp + i*inner (elements)          */
        movq    \cols, %r8
        imulq   %rax, %r8
        leaq    (\Zp, %r8, 8), %r8         /* z_row                            */
        movq    \inner, %r9
        imulq   %rax, %r9
        leaq    (\Xp, %r9, 8), %r9         /* x_row                            */

        movq    \cols, %r11
        shlq    $3, %r11                   /* row length in bytes              */

        /* ---------------- 16 column blocks, 4 ymm accumulators ---------- */
        movq    \Yp, %r10                  /* y block base (k = 0)             */
        movq    %r8, %rax                  /* z block base                     */
        movq    \cols, %rdx
        shrq    $4, %rdx                   /* whole 16-column blocks           */
        testq   %rdx, %rdx
        jz      .Lmtail\@

.Lmblk\@:
        movq    %r10, 64(%rsp)             /* y base of this block             */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        xorl    %ecx, %ecx                 /* k = 0                            */
.Lmk\@:
        cmpq    \inner, %rcx
        jae     .Lmstore\@
        vbroadcastsd (%r9, %rcx, 8), %ymm0 /* a = x_row[k]                     */
        vmovupd  0(%r10), %ymm5
        vmulpd  %ymm0, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 32(%r10), %ymm5
        vmulpd  %ymm0, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 64(%r10), %ymm5
        vmulpd  %ymm0, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        vmovupd 96(%r10), %ymm5
        vmulpd  %ymm0, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        addq    %r11, %r10                 /* next k-row of Y                  */
        incq    %rcx
        jmp     .Lmk\@

.Lmstore\@:
        vmovupd %ymm1,  0(%rax)
        vmovupd %ymm2, 32(%rax)
        vmovupd %ymm3, 64(%rax)
        vmovupd %ymm4, 96(%rax)
        addq    $128, %rax                 /* next 16 columns of Z             */
        movq    64(%rsp), %r10
        addq    $128, %r10                 /* next 16 columns of Y             */
        decq    %rdx
        jnz     .Lmblk\@

        /* ------------------- remaining columns of the row --------------- */
.Lmtail\@:
        movq    \cols, %rdx
        andl    $15, %edx                  /* columns not covered so far       */
        jz      .Lmrowend\@

        movq    \cols, %rax
        subq    %rdx, %rax                 /* index of the first tail column   */
        leaq    (%r8, %rax, 8), %rax       /* &z[i][first tail column]         */
        leaq    (\Yp, %rax, 8), %r10       /* &y[0][first tail column]         */

        movq    %rdx, %rcx
        shrq    $2, %rcx                   /* groups of 4 columns              */
        testq   %rcx, %rcx
        jz      .Lmtscalar\@

.Lmtvec\@:
        movq    %r10, 64(%rsp)
        vxorpd  %ymm1, %ymm1, %ymm1
        xorl    %edx, %edx
.Lmtk\@:
        cmpq    \inner, %rdx
        jae     .Lmtstore\@
        vbroadcastsd (%r9, %rdx, 8), %ymm0
        vmovupd (%r10), %ymm5
        vmulpd  %ymm0, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    %r11, %r10
        incq    %rdx
        jmp     .Lmtk\@
.Lmtstore\@:
        vmovupd %ymm1, (%rax)
        addq    $32, %rax                  /* one column group of Z            */
        movq    64(%rsp), %r10
        addq    $32, %r10                  /* one column group of Y            */
        decq    %rcx
        jnz     .Lmtvec\@

        /* last columns of the row, scalar dot products (at most three)      */
.Lmtscalar\@:
        movq    \cols, %rdx
        andl    $3, %edx
        jz      .Lmrowend\@
.Lmcol\@:
        movq    %r10, 64(%rsp)
        xorpd   %xmm1, %xmm1
        xorl    %ecx, %ecx
.Lmcolk\@:
        cmpq    \inner, %rcx
        jae     .Lmcolstore\@
        movsd   (%r9, %rcx, 8), %xmm0
        mulsd   (%r10), %xmm0
        addsd   %xmm0, %xmm1
        addq    %r11, %r10
        incq    %rcx
        jmp     .Lmcolk\@
.Lmcolstore\@:
        movsd   %xmm1, (%rax)
        addq    $8, %rax
        movq    64(%rsp), %r10
        addq    $8, %r10
        decq    %rdx
        jnz     .Lmcol\@

.Lmrowend\@:
        movq    56(%rsp), %rax             /* restore i                        */
        incq    %rax
        jmp     .Lmrow\@

.Lmend\@:
    .endm

/* --------------------------------------------------------------------- */

    .globl  mm3
    .type   mm3, @function
    .p2align 4
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $88, %rsp                  /* 16 byte aligned, scratch room    */

        /* dimensions in callee-saved registers */
        movq    %rdi, %r12                 /* ni                              */
        movq    %rsi, %r13                 /* nj                              */
        movq    %rdx, %r14                 /* nk                              */
        movq    %rcx, %r15                 /* nl                              */
        movq    %r8,  %rbx                 /* nm                              */

        /* pointers into the frame:  0=A 8=B 16=C 24=D 32=E 40=F 48=G       */
        movq    144(%rsp), %rax
        movq    %rax,  0(%rsp)             /* A                              */
        movq    152(%rsp), %rax
        movq    %rax,  8(%rsp)             /* B                              */
        movq    160(%rsp), %rax
        movq    %rax, 16(%rsp)             /* C                              */
        movq    168(%rsp), %rax
        movq    %rax, 24(%rsp)             /* D                              */
        movq    %r9,        32(%rsp)       /* E                              */
        movq    176(%rsp), %rax
        movq    %rax, 40(%rsp)             /* F                              */
        movq    184(%rsp), %rax
        movq    %rax, 48(%rsp)             /* G                              */

        /* -------- E = A * B  (ni x nk) * (nk x nj)  ->  (ni x nj) --------- */
        movq     0(%rsp), %rdi             /* A                              */
        movq     8(%rsp), %rsi             /* B                              */
        movq    32(%rsp), %rbp             /* E                              */
        mmul    %r12, %r14, %r13, %rdi, %rsi, %rbp

        /* -------- F = C * D  (nj x nm) * (nm x nl)  ->  (nj x nl) --------- */
        movq    16(%rsp), %rdi             /* C                              */
        movq    24(%rsp), %rsi             /* D                              */
        movq    40(%rsp), %rbp             /* F                              */
        mmul    %r13, %rbx, %r15, %rdi, %rsi, %rbp

        /* -------- G = E * F (ni x nj) * (nj x nl)  ->  (ni x nl) --------- */
        movq    32(%rsp), %rdi             /* E                              */
        movq    40(%rsp), %rsi             /* F                              */
        movq    48(%rsp), %rbp             /* G                              */
        mmul    %r12, %r13, %r15, %rdi, %rsi, %rbp

        vzeroupper
        addq    $88, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
