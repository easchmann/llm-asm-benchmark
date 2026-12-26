/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G);
 *
 *   E = A * B   (ni x nk) x (nk x nj)  ->  ni x nj
 *   F = C * D   (nj x nm) x (nm x nl)  ->  nj x nl
 *   G = E * F   (ni x nj) x (nj x nl)  ->  ni x nl
 *
 * All matrices are row-major doubles, 8 bytes per element.  E and F are
 * pure scratch.  System V AMD64 ABI, GNU as, AT&T syntax, AVX (256-bit),
 * no calls.
 *
 * Frame after the prologue:
 *   0(%rsp)   base of the right matrix of the current phase (B / D / F)
 *   8(%rsp)   ncol >> 4    16-column blocks per row
 *   16(%rsp)  ncol & 15    remaining columns per row
 *   24(%rsp) saved %r15   32 saved %r14   40 saved %r13
 *   48(%rsp) saved %r12   56 saved %rbx   64 saved %rbp
 *   72(%rsp) return address
 *   80(%rsp) A    88 B    96 F   104 C   112 D   120 G
 *
 * Permanent: %rbp = E, %rbx = nj, %r12 = ni, %r14 = nl, %r15 = nm,
 *            %r13 = nk on input (reused as the row counter afterwards).
 *
 * Per phase (out(r,q) = sum_t left(r,t) * right(t,q)):
 *   %r10 = leftStr = 8*nred   (row stride of the left matrix)
 *   %r9  = rowStr  = 8*ncol   (row stride of right matrix and of output)
 *   %rdi = current left row base,  %rsi = current right column base,
 *   %rax = current output write position
 *   %r8  = 8*t, %rdx = t*rowStr  (reduction cursors)
 *   %rcx = remaining 16-column blocks, %r11 = remaining scalar columns,
 *   %r13 = remaining rows.
 */

        .text

        /*------------------------------------------------------------------
         * reduction kernels: accumulator(s) = sum_t left(r,t)*right(t,q..)
         * %rdi = left row base, %rsi = right column-block base,
         * %r8 = 8*t, %rdx = t*rowStr, %r10 = leftStr, %r9 = rowStr.
         * Results are stored to (%rax).  %rcx and %r11 are preserved.
         *------------------------------------------------------------------*/
        .macro  RED16 tag
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %r8, %r8
        xorq    %rdx, %rdx
.Lt16\tag:
        vbroadcastsd (%rdi,%r8), %ymm4
        vmovupd (%rsi,%rdx), %ymm5
        vmovupd 32(%rsi,%rdx), %ymm6
        vmovupd 64(%rsi,%rdx), %ymm7
        vmovupd 96(%rsi,%rdx), %ymm8
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm6, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm7, %ymm4, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  %ymm8, %ymm4, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3
        addq    $8, %r8
        addq    %r9, %rdx
        cmpq    %r10, %r8
        jb      .Lt16\tag
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        vmovupd %ymm2, 64(%rax)
        vmovupd %ymm3, 96(%rax)
        .endm

        .macro  RED8 tag
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xorq    %r8, %r8
        xorq    %rdx, %rdx
.Lt8\tag:
        vbroadcastsd (%rdi,%r8), %ymm4
        vmovupd (%rsi,%rdx), %ymm5
        vmovupd 32(%rsi,%rdx), %ymm6
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm6, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        addq    $8, %r8
        addq    %r9, %rdx
        cmpq    %r10, %r8
        jb      .Lt8\tag
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        .endm

        .macro  RED4 tag
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r8, %r8
        xorq    %rdx, %rdx
.Lt4\tag:
        vbroadcastsd (%rdi,%r8), %ymm4
        vmovupd (%rsi,%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    $8, %r8
        addq    %r9, %rdx
        cmpq    %r10, %r8
        jb      .Lt4\tag
        vmovupd %ymm0, (%rax)
        .endm

        .macro  RED1 tag
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %r8, %r8
        xorq    %rdx, %rdx
.Lt1\tag:
        vmovsd  (%rdi,%r8), %xmm1
        vmovsd  (%rsi,%rdx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r8
        addq    %r9, %rdx
        cmpq    %r10, %r8
        jb      .Lt1\tag
        vmovsd  %xmm0, (%rax)
        .endm

        /*------------------------------------------------------------------
         * PHA tag, NROW, NRED, NCOL, LEFT, RIGHT, OUT
         * one complete product phase
         *------------------------------------------------------------------*/
        .macro  PHA tag, NROW, NRED, NCOL, LEFT, RIGHT, OUT

        movq    \NRED, %r10
        salq    $3, %r10                /* leftStr = 8*nred              */
        movq    \NCOL, %r9
        salq    $3, %r9                 /* rowStr  = 8*ncol              */
        movq    \NCOL, %rcx
        shrq    $4, %rcx                /* 16-column blocks per row      */
        movq    %rcx, 8(%rsp)
        movq    \NCOL, %r11
        andq    $15, %r11               /* remaining columns per row     */
        movq    %r11, 16(%rsp)
        movq    \LEFT, %rdi             /* left matrix                   */
        movq    \RIGHT, %rsi            /* right matrix                  */
        movq    %rsi, 0(%rsp)           /* reloaded at the start of rows */
        movq    \OUT, %rax              /* output matrix                 */
        movq    \NROW, %r13             /* rows ( >= 1 )                 */

        /* ---- row loop (do-while, nrow >= 1) -------------------------- */
.Lrows\tag:
        movq    0(%rsp), %rsi           /* right matrix base             */
        movq    8(%rsp), %rcx           /* 16-column blocks this row     */
        testq   %rcx, %rcx
        jz      .Lrem\tag

.Lv16\tag:
        RED16   \tag
        addq    $128, %rax
        addq    $128, %rsi
        decq    %rcx
        jnz     .Lv16\tag

        /* ---- remainder columns -------------------------------------- */
.Lrem\tag:
        movq    16(%rsp), %r11
        cmpq    $8, %r11
        jb      .Ltry4\tag
        RED8    \tag
        addq    $64, %rax
        addq    $64, %rsi
        subq    $8, %r11

.Ltry4\tag:
        cmpq    $4, %r11
        jb      .Ltry1\tag
        RED4    \tag
        addq    $32, %rax
        addq    $32, %rsi
        subq    $4, %r11

.Ltry1\tag:
        testq   %r11, %r11
        jz      .Lrowend\tag

.Lv1\tag:
        RED1    \tag
        addq    $8, %rax
        addq    $8, %rsi
        decq    %r11
        jnz     .Lv1\tag

        /* ---- next row ----------------------------------------------- */
.Lrowend\tag:
        addq    %r10, %rdi              /* next left row                 */
        decq    %r13
        jnz     .Lrows\tag
        .endm


        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp

        /* save the runtime sizes into callee-saved registers */
        movq    %rdi, %r12              /* ni */
        movq    %rsi, %rbx              /* nj */
        movq    %rdx, %r13              /* nk */
        movq    %rcx, %r14              /* nl */
        movq    %r8,  %r15              /* nm */
        movq    %r9,  %rbp              /* E  */

        /* E = A * B : (ni x nk) x (nk x nj) -> ni x nj
           nrow = ni(%r12), nred = nk(%r13), ncol = nj(%rbx) */
        PHA     1, %r12, %r13, %rbx, 80(%rsp), 88(%rsp), %rbp

        /* F = C * D : (nj x nm) x (nm x nl) -> nj x nl
           nrow = nj(%rbx), nred = nm(%r15), ncol = nl(%r14) */
        PHA     2, %rbx, %r15, %r14, 104(%rsp), 112(%rsp), 96(%rsp)

        /* G = E * F : (ni x nj) x (nj x nl) -> ni x nl
           nrow = ni(%r12), nred = nj(%rbx), ncol = nl(%r14) */
        PHA     3, %r12, %rbx, %r14, %rbp, 96(%rsp), 120(%rsp)

        vzeroupper

        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
