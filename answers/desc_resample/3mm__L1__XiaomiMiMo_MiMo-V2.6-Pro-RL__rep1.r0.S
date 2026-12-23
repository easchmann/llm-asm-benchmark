/*
 *  mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
 *
 *      E = A * B          (ni x nk) * (nk x nj)  ->  ni x nj
 *      F = C * D          (nj x nm) * (nm x nl)  ->  nj x nl
 *      G = E * F          (ni x nj) * (nj x nl)  ->  ni x nl
 *
 *  All matrices are row-major doubles.
 *  x86-64, System V ABI, GNU assembler (AT&T), AVX2 / FMA.
 */

/*------------------------------------------------------------------------*
 *  MATMUL:  multiply a (R x K) matrix by a (K x N) matrix.
 *
 *  The macro reads its parameters from the local stack slots:
 *      -0x38(%rbp)  left  matrix base (R x K)
 *      -0x40(%rbp)  right matrix base (K x N)
 *      -0x48(%rbp)  result matrix base (R x N)
 *      -0x50(%rbp)  R  (rows of result)
 *      -0x58(%rbp)  N  (columns of result)
 *      -0x60(%rbp)  K  (inner dimension)
 *
 *  Works on 8 result columns at a time (two ymm accumulators), using a
 *  broadcast of the left element and FMA on the right matrix row.
 *  A masked tail (vmaskmovpd) handles 1..7 leftover columns without ever
 *  touching memory outside the arrays.
 *
 *  Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, ymm0-ymm6
 *------------------------------------------------------------------------*/
        .macro  MATMUL
        /* strides and row loop state */
        movq    -0x58(%rbp), %r8        /* N                            */
        leaq    (,%r8,8), %r8           /* row stride of right/res (B)  */
        movq    -0x60(%rbp), %r9        /* K                            */
        leaq    (,%r9,8), %r9           /* row stride of left           */
        movq    -0x50(%rbp), %rax
        movq    %rax, -0x68(%rbp)       /* row counter                  */
        movq    -0x48(%rbp), %rax
        movq    %rax, -0x70(%rbp)       /* current result row base      */
        movq    -0x38(%rbp), %rax
        movq    %rax, -0x78(%rbp)       /* current left row base        */

.Lmm_i\@:
        movq    -0x70(%rbp), %rax       /* result row base              */
        movq    -0x78(%rbp), %rsi       /* left row base                */
        xorl    %r10d, %r10d            /* column offset (bytes)        */

.Lmm_j\@:
        movq    %r8, %r11
        subq    %r10, %r11              /* bytes still left in the row  */
        cmpq    $64, %r11
        jb      .Lmm_tail\@             /* fewer than 8 columns left    */

        /* ---- full block of 8 columns ---------------------------------*/
        movq    -0x40(%rbp), %rcx
        addq    %r10, %rcx              /* right row + column offset    */
        movq    %rsi, %r11              /* left pointer (per k)         */
        movq    -0x60(%rbp), %rdi       /* inner loop counter           */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1

.Lmm_k\@:
        vbroadcastsd (%r11), %ymm3      /* left(i,k)                    */
        vmovupd (%rcx), %ymm4           /* right(k, j   .. j+3)         */
        vmovupd 32(%rcx), %ymm5         /* right(k, j+4 .. j+7)         */
        vfmadd231pd %ymm4, %ymm3, %ymm0
        vfmadd231pd %ymm5, %ymm3, %ymm1
        addq    %r9, %r11               /* next k of the left row       */
        addq    %r8, %rcx               /* next row of right matrix     */
        decq    %rdi
        jnz     .Lmm_k\@

        leaq    (%rax,%r10), %rdx
        vmovupd %ymm0, (%rdx)
        vmovupd %ymm1, 32(%rdx)
        addq    $64, %r10
        jmp     .Lmm_j\@

.Lmm_tail\@:
        testq   %r11, %r11              /* exactly filled?              */
        jz      .Lmm_next_i\@
        shrq    $3, %r11                /* 1..7 columns left            */
        leaq    .Lmm_mask(%rip), %rdx
        salq    $5, %r11                /* 32 bytes per mask entry      */
        vmovupd (%rdx,%r11), %ymm6      /* tail mask                    */
        movq    -0x40(%rbp), %rcx
        addq    %r10, %rcx              /* right row + column offset    */
        leaq    (%rax,%r10), %rdx       /* destination                  */
        movq    %rsi, %r11              /* left pointer (per k)         */
        movq    -0x60(%rbp), %rdi       /* inner loop counter           */
        vxorpd  %ymm0, %ymm0, %ymm0

.Lmm_kt\@:
        vbroadcastsd (%r11), %ymm3      /* left(i,k)                    */
        vmaskmovpd (%rcx), %ymm6, %ymm4 /* partial right row            */
        vfmadd231pd %ymm4, %ymm3, %ymm0
        addq    %r9, %r11
        addq    %r8, %rcx
        decq    %rdi
        jnz     .Lmm_kt\@

        vmaskmovpd %ymm0, %ymm6, (%rdx) /* partial result row           */

.Lmm_next_i\@:
        addq    %r8, -0x70(%rbp)        /* next result row              */
        addq    %r9, -0x78(%rbp)        /* next left row                */
        decq    -0x68(%rbp)
        jnz     .Lmm_i\@
        .endm
/*------------------------------------------------------------------------*/


        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0x98, %rsp             /* 16-byte aligned frame        */

        /* register arguments */
        movq    %r9,  -0x30(%rbp)       /* E                            */
        movq    %rdi, %r12              /* ni                           */
        movq    %rsi, %r13              /* nj                           */
        movq    %rdx, %r14              /* nk                           */
        movq    %rcx, %r15              /* nl                           */
        movq    %r8,  %rbx              /* nm                           */

        /*---------------- E = A * B -----------------------------------*/
        movq    16(%rbp), %rax          /* A   (ni x nk)                */
        movq    %rax, -0x38(%rbp)
        movq    24(%rbp), %rax          /* B   (nk x nj)                */
        movq    %rax, -0x40(%rbp)
        movq    -0x30(%rbp), %rax       /* E   (ni x nj)                */
        movq    %rax, -0x48(%rbp)
        movq    %r12, -0x50(%rbp)       /* R  = ni                      */
        movq    %r13, -0x58(%rbp)       /* N  = nj                      */
        movq    %r14, -0x60(%rbp)       /* K  = nk                      */
        MATMUL

        /*---------------- F = C * D -----------------------------------*/
        movq    40(%rbp), %rax          /* C   (nj x nm)                */
        movq    %rax, -0x38(%rbp)
        movq    48(%rbp), %rax          /* D   (nm x nl)                */
        movq    %rax, -0x40(%rbp)
        movq    32(%rbp), %rax          /* F   (nj x nl)                */
        movq    %rax, -0x48(%rbp)
        movq    %r13, -0x50(%rbp)       /* R  = nj                      */
        movq    %r15, -0x58(%rbp)       /* N  = nl                      */
        movq    %rbx, -0x60(%rbp)       /* K  = nm                      */
        MATMUL

        /*---------------- G = E * F -----------------------------------*/
        movq    -0x30(%rbp), %rax       /* E   (ni x nj)                */
        movq    %rax, -0x38(%rbp)
        movq    32(%rbp), %rax          /* F   (nj x nl)                */
        movq    %rax, -0x40(%rbp)
        movq    56(%rbp), %rax          /* G   (ni x nl)                */
        movq    %rax, -0x48(%rbp)
        movq    %r12, -0x50(%rbp)       /* R  = ni                      */
        movq    %r15, -0x58(%rbp)       /* N  = nl                      */
        movq    %r13, -0x60(%rbp)       /* K  = nj                      */
        MATMUL

        vzeroupper
        addq    $0x98, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3


/*------------------------------------------------------------------------*
 *  256 bit masks for the 1..7 element tails
 *  entry t (offset t*32) enables the lowest t doubles
 *------------------------------------------------------------------------*/
        .section .rodata
        .align 32
.Lmm_mask:
        .quad   0, 0, 0, 0                              /* t = 0 */
        .quad   -1, 0, 0, 0                             /* t = 1 */
        .quad   -1, -1, 0, 0                            /* t = 2 */
        .quad   -1, -1, -1, 0                           /* t = 3 */
        .quad   -1, -1, -1, -1                          /* t = 4 */
        .quad   -1, -1, -1, -1, -1, 0, 0, 0             /* t = 5 */
        .quad   -1, -1, -1, -1, -1, -1, 0, 0            /* t = 6 */
        .quad   -1, -1, -1, -1, -1, -1, -1, 0           /* t = 7 */
