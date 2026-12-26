/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G);
 *
 *   G (ni x nl) = (A x B) x (C x D)
 *   E : ni x nj = A x B        (A is ni x nk, B is nk x nj)
 *   F : nj x nl = C x D        (C is nj x nm, D is nm x nl)
 *   G : ni x nl = E x F
 *
 * System V AMD64: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 *                 stack: A,B,F,C,D,G
 */

        .section        .note.GNU-stack,"",@progbits
        .text

 ---------------------------------------------------------------------
 * MATMUL : O (p x r) += M (p x q) * N (q x r),  all row major
 *
 *   in : r8 = p (rows of M/O), r9 = q (inner), r10 = r (cols of N/O)
 *        r11 = M, rbx = N, rbp = O
 *   The output row is built with 16 wide blocks (4 accumulator
 *   chains), then 4 wide blocks, then scalar columns for the
 *   remaining 0..3 columns of every row.
 *   Clobbers rax,rcx,rdx,rsi,rdi,r8-r11,rbp and ymm0-4.
 *   Does not touch rbx or r12-r15.
 ---------------------------------------------------------------------
        .macro  MATMUL

        imulq   %r10, %r8               /* r8 = p * r            */
        shlq    $3, %r8                 /* r8 = p * r * 8        */
        addq    %rbp, %r8               /* r8 = end of O         */
        movq    %rbp, %rsi              /* rsi = running O ptr   */
        movq    %r8, %rbp               /* rbp = end of O        */
        shlq    $3, %r10                /* r10 = r * 8 (stride)  */

/* -- one output row ---------------------------------------------- */
.Lrow\@:
        leaq    (%rsi,%r10), %rdx       /* rdx = end of this row */
        leaq    (%r11,%r9,8), %rdi      /* rdi = end of M row    */
        movq    %rbx, %r8               /* r8 = N column pointer */

/* -- 16 columns at a time --------------------------------------- */
.L16\@:
        leaq    128(%rsi), %rax
        cmpq    %rdx, %rax
        ja      .L4\@
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %r11, %rax              /* mptr                  */
        movq    %r8, %rcx               /* nptr                  */
.L16k\@:
        vbroadcastsd (%rax), %ymm4
        vfmadd231pd  (%rcx), %ymm4, %ymm0
        vfmadd231pd 32(%rcx), %ymm4, %ymm1
        vfmadd231pd 64(%rcx), %ymm4, %ymm2
        vfmadd231pd 96(%rcx), %ymm4, %ymm3
        addq    $8, %rax                /* next entry of M row   */
        addq    %r10, %rcx              /* next row of N         */
        cmpq    %rdi, %rax
        jne     .L16k\@
        vmovupd %ymm0,  (%rsi)
        vmovupd %ymm1, 32(%rsi)
        vmovupd %ymm2, 64(%rsi)
        vmovupd %ymm3, 96(%rsi)
        addq    $128, %rsi
        addq    $128, %r8
        jmp     .L16\@

/* -- 4 columns at a time ---------------------------------------- */
.L4\@:
        leaq    32(%rsi), %rax
        cmpq    %rdx, %rax
        ja      .Lt\@
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r11, %rax
        movq    %r8, %rcx
.L4k\@:
        vbroadcastsd (%rax), %ymm4
        vfmadd231pd  (%rcx), %ymm4, %ymm0
        addq    $8, %rax
        addq    %r10, %rcx
        cmpq    %rdi, %rax
        jne     .L4k\@
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        addq    $32, %r8
        jmp     .L4\@

/* -- last 0..3 columns, scalar ---------------------------------- */
.Lt\@:
        cmpq    %rdx, %rsi
        jae     .Lnext\@
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r11, %rax
        movq    %r8, %rcx
.Ltk\@:
        vmovsd  (%rax), %xmm1
        vmulsd  (%rcx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rax
        addq    %r10, %rcx
        cmpq    %rdi, %rax
        jne     .Ltk\@
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        addq    $8, %r8
        jmp     .Lt\@

/* -- next row --------------------------------------------------- */
.Lnext\@:
        leaq    (%r11,%r9,8), %r11      /* M row pointer        */
        cmpq    %rbp, %rsi              /* rsi = start of next  */
        jb      .Lrow\@
        .endm

        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp               /* rsp == 0 (mod 16)    */

        movq    %rdi, %r12              /* ni                   */
        movq    %rsi, %r13              /* nj                   */
        movq    %rdx, %r14              /* nk                   */
        movq    %rcx, %r15              /* nl                   */
        movq    %r8, (%rsp)             /* nm                   */
        movq    %r9, 8(%rsp)            /* E                    */

        /* ---- E = A * B :  (ni x nk) * (nk x nj) = ni x nj ---- */
        movq    %r12, %r8               /* p = ni               */
        movq    %r14, %r9               /* q = nk               */
        movq    %r13, %r10              /* r = nj               */
        movq    80(%rsp), %r11          /* M = A                */
        movq    88(%rsp), %rbx          /* N = B                */
        movq    8(%rsp), %rbp           /* O = E                */
        MATMUL

        /* ---- F = C * D :  (nj x nm) * (nm x nl) = nj x nl ---- */
        movq    %r13, %r8               /* p = nj               */
        movq    (%rsp), %r9             /* q = nm               */
        movq    %r15, %r10              /* r = nl               */
        movq    104(%rsp), %r11         /* M = C                */
        movq    112(%rsp), %rbx         /* N = D                */
        movq    96(%rsp), %rbp          /* O = F                */
        MATMUL

        /* ---- G = E * F : (ni x nj) * (nj x nl) = ni x nl ---- */
        movq    %r12, %r8               /* p = ni               */
        movq    %r13, %r9               /* q = nj               */
        movq    %r15, %r10              /* r = nl               */
        movq    8(%rsp), %r11           /* M = E                */
        movq    96(%rsp), %rbx          /* N = F                */
        movq    120(%rsp), %rbp         /* O = G                */
        MATMUL

        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3
