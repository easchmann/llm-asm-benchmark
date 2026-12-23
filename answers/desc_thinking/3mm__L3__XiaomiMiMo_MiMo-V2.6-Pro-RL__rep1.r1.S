/*
 *  mm3( ni, nj, nk, nl, nm, E, A, B, F, C, D, G )
 *
 *      E = A * B        A : ni x nk    B : nk x nj    E : ni x nj   (scratch)
 *      F = C * D        C : nj x nm    D : nm x nl    F : nj x nl   (scratch)
 *      G = E * F        E : ni x nj    F : nj x nl    G : ni x nl   (output)
 *
 *  All matrices are stored row-major: element (i,j) of a c-column matrix
 *  lives at index i*c + j.
 *
 *  System V AMD64 ABI argument locations at the entry of the function:
 *
 *      %rdi = ni    %rsi = nj    %rdx = nk    %rcx = nl    %r8 = nm
 *      %r9  = E
 *      8(%rsp) = A   16(%rsp) = B   24(%rsp) = F
 *     32(%rsp) = C   40(%rsp) = D   48(%rsp) = G        <- note the order!
 *
 *  Only AVX / SSE2 instructions are used (no AVX-512), no other function is
 *  ever called and nothing outside of the three arrays that belong to a
 *  product is accessed.
 */

        .text

/* --------------------------------------------------------------------
 * mmul rows, inner, cols, Xp, Yp, Zp
 *
 *      Zp[ rows x cols ] = Xp[ rows x inner ] * Yp[ inner x cols ]
 *
 *  rows, inner, cols : registers holding the three dimensions
 *  Xp,   Yp,   Zp    : registers holding the three base addresses
 *
 *  Clobbers: %rax %rcx %rdx %r8 %r9 %r10 %r11, all ymm/xmm registers and
 *  the private stack slots 56(%rsp) and 64(%rsp).  The six parameters are
 *  never modified.
 *
 *  Algorithm: for one row of Z, all of the row pointers of Y are streamed
 *  through cache while two ymm accumulators hold 8 consecutive output
 *  columns; therefore each row of Z is written exactly once.  A 4-column
 *  group and up to three scalar columns handle the tail.
 * -------------------------------------------------------------------- */

        .macro  mmul rows, inner, cols, Xp, Yp, Zp

        xorq    %rax, %rax                  /* i = 0                             */
.Lrow\@:
        cmpq    \rows, %rax
        jae     .Lmend\@

        movq    %rax, 56(%rsp)              /* keep i for the next row           */

        /* z_row = Zp + i*cols*8 ,  x_row = Xp + i*inner*8 */
        movq    \cols, %r8
        imulq   %rax, %r8
        leaq    (\Zp, %r8, 8), %r8          /* z_row                             */
        movq    \inner, %r9
        imulq   %rax, %r9
        leaq    (\Xp, %r9, 8), %r9          /* x_row                             */

        movq    \cols, %r11
        shlq    $3, %r11                    /* length of one Y row in bytes      */

        movq    \Yp, %r10                   /* column cursor in Y                */
        movq    %r8, %rax                   /* column cursor in Z                */
        movq    \cols, %rdx
        shrq    $3, %rdx                    /* number of 8 column blocks         */
        jz      .Lmrest\@

        /* ------------------- 8 column blocks ---------------------------- */
.Lm8\@:
        movq    %r10, 64(%rsp)              /* start of this column block        */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        xorq    %rcx, %rcx                  /* k = 0                             */
.Lmk\@:
        cmpq    \inner, %rcx
        jae     .Lm8s\@
        vbroadcastsd (%r9, %rcx, 8), %ymm0  /* a = x_row[k]                      */
        vmovupd (%r10), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd 32(%r10), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    %r11, %r10                  /* next row of Y                     */
        incq    %rcx
        jmp     .Lmk\@
.Lm8s\@:
        vmovupd %ymm1, (%rax)
        vmovupd %ymm2, 32(%rax)
        addq    $64, %rax                   /* next 8 columns of Z               */
        movq    64(%rsp), %r10
        addq    $64, %r10                   /* next 8 columns of Y               */
        decq    %rdx
        jnz     .Lm8\@

        /* ------------------- remaining columns -------------------------- */
.Lmrest\@:
        movq    \cols, %rdx
        andq    $7, %rdx                    /* columns still missing, 0..7       */
        jz      .Lmrowend\@
        cmpq    $4, %rdx
        jb      .Lmscal\@

        /* one 4 column group */
        movq    %r10, 64(%rsp)
        vxorpd  %ymm1, %ymm1, %ymm1
        xorq    %rcx, %rcx
.Lmk4\@:
        cmpq    \inner, %rcx
        jae     .Lm4s\@
        vbroadcastsd (%r9, %rcx, 8), %ymm0
        vmovupd (%r10), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    %r11, %r10
        incq    %rcx
        jmp     .Lmk4\@
.Lm4s\@:
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        movq    64(%rsp), %r10
        addq    $32, %r10

        /* up to three scalar columns */
.Lmscal\@:
        movq    \cols, %rdx
        andq    $3, %rdx                    /* 0, 1, 2 or 3 columns              */
        jz      .Lmrowend\@
.Lmsloop\@:
        movq    %r10, 64(%rsp)
        vxorpd  %xmm1, %xmm1, %xmm1
        xorq    %rcx, %rcx
.Lmsk\@:
        cmpq    \inner, %rcx
        jae     .Lmss\@
        vmovsd  (%r9, %rcx, 8), %xmm0
        vmulsd  (%r10), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm1, %xmm1
        addq    %r11, %r10
        incq    %rcx
        jmp     .Lmsk\@
.Lmss\@:
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        movq    64(%rsp), %r10
        addq    $8, %r10
        decq    %rdx
        jnz     .Lmsloop\@

.Lmrowend\@:
        movq    56(%rsp), %rax              /* restore i                         */
        incq    %rax
        jmp     .Lrow\@

.Lmend\@:
        .endm

/* ==================================================================== */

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
        subq    $120, %rsp                  /* 16 byte aligned, private scratch  */

        /*
         * Layout of the stack right now (%rsp = entry %rsp - 168):
         *   0(%rsp) A   8(%rsp) B  16(%rsp) C  24(%rsp) D
         *  32(%rsp) E  40(%rsp) F  48(%rsp) G
         *  56(%rsp), 64(%rsp) : scratch used by the "mmul" macro
         *
         * entry %rsp slot contents (relative to the current %rsp):
         *  176 = A, 184 = B, 192 = F, 200 = C, 208 = D, 216 = G
         */

        /* dimensions in callee saved registers */
        movq    %rdi, %r12                  /* ni                                */
        movq    %rsi, %r13                  /* nj                                */
        movq    %rdx, %r14                  /* nk                                */
        movq    %rcx, %r15                  /* nl                                */
        movq    %r8,  %rbx                  /* nm                                */

        /* pointers */
        movq    %r9,       32(%rsp)         /* E                                 */
        movq    176(%rsp), %rax
        movq    %rax,       0(%rsp)         /* A                                 */
        movq    184(%rsp), %rax
        movq    %rax,       8(%rsp)         /* B                                 */
        movq    192(%rsp), %rax
        movq    %rax,      40(%rsp)         /* F                                 */
        movq    200(%rsp), %rax
        movq    %rax,      16(%rsp)         /* C                                 */
        movq    208(%rsp), %rax
        movq    %rax,      24(%rsp)         /* D                                 */
        movq    216(%rsp), %rax
        movq    %rax,      48(%rsp)         /* G                                 */

        /* ---- E = A * B : (ni x nk) * (nk x nj)  ->  (ni x nj) ---------- */
        movq      0(%rsp), %rdi             /* A                                 */
        movq      8(%rsp), %rsi             /* B                                 */
        movq     32(%rsp), %rbp             /* E                                 */
        mmul    %r12, %r14, %r13, %rdi, %rsi, %rbp

        /* ---- F = C * D : (nj x nm) * (nm x nl)  ->  (nj x nl) ---------- */
        movq     16(%rsp), %rdi             /* C                                 */
        movq     24(%rsp), %rsi             /* D                                 */
        movq     40(%rsp), %rbp             /* F                                 */
        mmul    %r13, %rbx, %r15, %rdi, %rsi, %rbp

        /* ---- G = E * F : (ni x nj) * (nj x nl)  ->  (ni x nl) ---------- */
        movq     32(%rsp), %rdi             /* E                                 */
        movq     40(%rsp), %rsi             /* F                                 */
        movq     48(%rsp), %rbp             /* G                                 */
        mmul    %r12, %r13, %r15, %rdi, %rsi, %rbp

        vzeroupper
        addq    $120, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
