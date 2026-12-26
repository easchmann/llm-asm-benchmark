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
 * All matrices are row major, doubles, 8 bytes per element.
 * E and F are pure scratch.  System V AMD64 ABI, GNU as, AT&T syntax,
 * AVX (256-bit) only, no calls.
 *
 * Frame after the prologue:
 *   0(%rsp)  base of the right matrix of the current phase (B / D / F)
 *   8(%rsp)  ncol >> 2   vector column blocks per row
 *   16(%rsp) ncol & 3    scalar tail columns per row
 *   24(%rsp) saved %r15      32 saved %r14   40 saved %r13
 *   48(%rsp) saved %r12      56 saved %rbx   64 saved %rbp
 *   72(%rsp) return address
 *   80(%rsp) A     88 B     96 F    104 C    112 D    120 G
 *
 * Permanent register assignments:
 *   %rbp = E, %rbx = nj, %r12 = ni, %r14 = nl, %r15 = nm
 *   %r13 = nk (phase 1 only), then reused as the row counter per phase
 *
 * Per phase register assignments (out(r,q) = sum_t left(r,t)*right(t,q)):
 *   %r10 = leftStr  = 8*nred (row stride of the left matrix)
 *   %r9  = rowStr   = 8*ncol (row stride of right matrix and of the output)
 *   %rdi = left row cursor          (%rdi + 8*t  is left(r,t))
 *   %rsi = right column cursor      (%rsi + t*rowStr is right(t,q))
 *   %rax = output write cursor
 *   %r8  = 8*t, %rdx = t*rowStr (walked by the reduction loops)
 *   %rcx = remaining 4-column blocks, %r11 = remaining scalar tail columns,
 *   %r13 = remaining rows
 */

        .text

        /*----------------------------------------------------------------------
         * PHA tag, NROW, NRED, NCOL, LEFT, RIGHT, OUT
         *
         * One product phase.  tag is a unique label suffix (1, 2, 3).
         * NROW / NRED / NCOL are registers holding the runtime sizes,
         * LEFT / RIGHT / OUT are pointer expressions (register or memory).
         *----------------------------------------------------------------------*/
        .macro  PHA tag, NROW, NRED, NCOL, LEFT, RIGHT, OUT

        /* --- phase set up ---------------------------------------------- */
        movq    \NRED, %r10
        salq    $3, %r10                    /* leftStr = 8*nred          */
        movq    \NCOL, %r9
        salq    $3, %r9                     /* rowStr  = 8*ncol          */
        movq    \NCOL, %rcx
        shrq    $2, %rcx                    /* vector blocks per row     */
        movq    %rcx, 8(%rsp)
        movq    \NCOL, %r11
        andq    $3, %r11                    /* scalar tail columns       */
        movq    %r11, 16(%rsp)
        movq    \LEFT, %rdi                 /* left matrix               */
        movq    \RIGHT, %rsi                /* right matrix              */
        movq    %rsi, 0(%rsp)               /* remembered for every row  */
        movq    \OUT, %rax                  /* output                    */
        movq    \NROW, %r13                 /* rows (>= 1)               */

        /* --- row loop (do-while, nrow >= 1) ---------------------------- */
.Lrows\tag:
        movq    0(%rsp), %rsi               /* right matrix base         */
        movq    8(%rsp), %rcx               /* column blocks this row    */
        movq    16(%rsp), %r11              /* tail columns this row     */
        testq   %rcx, %rcx
        jz      .Ltail\tag

        /* --- 4-column vector blocks ------------------------------------ */
.Lvblk\tag:
        vxorpd  %ymm0, %ymm0, %ymm0         /* accumulator = 0           */
        xorq    %r8, %r8                    /* t index (bytes)           */
        xorq    %rdx, %rdx
        /* reduction loop (do-while, nred >= 1) */
.Lvred\tag:
        vbroadcastsd (%rdi,%r8), %ymm1      /* left(r,t) x 4             */
        vmovupd (%rsi,%rdx), %ymm2          /* right(t,q..q+3)           */
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $8, %r8
        addq    %r9, %rdx
        cmpq    %r10, %r8
        jb      .Lvred\tag
        vmovupd %ymm0, (%rax)               /* out(r,q..q+3)             */
        addq    $32, %rax
        addq    $32, %rsi
        decq    %rcx
        jnz     .Lvblk\tag

        /* --- scalar tail columns --------------------------------------- */
.Ltail\tag:
        testq   %r11, %r11
        jz      .Lrowend\tag
.Lscol\tag:
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %r8, %r8
        xorq    %rdx, %rdx
.Lsred\tag:
        vmovsd  (%rdi,%r8), %xmm1
        vmovsd  (%rsi,%rdx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %r8
        addq    %r9, %rdx
        cmpq    %r10, %r8
        jb      .Lsred\tag
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax                    /* next output column        */
        addq    $8, %rsi                    /* next right column         */
        decq    %r11
        jnz     .Lscol\tag

        /* --- next row -------------------------------------------------- */
.Lrowend\tag:
        addq    %r10, %rdi                  /* next left row             */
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
        subq    $24, %rsp                   /* 48+24 = 72 -> %rsp 16-B aligned */

        movq    %r9, %rbp                   /* %rbp = E (kept for phase 3) */

        /* E = A * B : (ni x nk) x (nk x nj) -> ni x nj
         *   nrow = ni(%r12), nred = nk(%r13), ncol = nj(%rbx)            */
        PHA     1, %r12, %r13, %rbx, 80(%rsp), 88(%rsp), %rbp

        /* F = C * D : (nj x nm) x (nm x nl) -> nj x nl
         *   nrow = nj(%rbx), nred = nm(%r15), ncol = nl(%r14)            */
        PHA     2, %rbx, %r15, %r14, 104(%rsp), 112(%rsp), 96(%rsp)

        /* G = E * F : (ni x nj) x (nj x nl) -> ni x nl
         *   nrow = ni(%r12), nred = nj(%rbx), ncol = nl(%r14)            */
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
