/* mm3:  G = (A*B)(C*D)
 *
 *   A : ni x nk     B : nk x nj     E : ni x nj   (scratch)
 *   C : nj x nm     D : nm x nl     F : nj x nl   (scratch)
 *   G : ni x nl
 *
 * All matrices are stored row-major.  No AVX-512, no calls.
 */

        .text

        /*  GEMM pR, rR, qR, Xsrc, Ysrc, Zsrc
         *
         *  computes X(p x q) = Y(p x r) * Z(r x q)
         *
         *  pR, rR, qR are read-only registers holding the sizes,
         *  Xsrc, Ysrc, Zsrc are source operands for the three base
         *  pointers (%r9 or a stack slot).
         *
         *  Clobbers: rax, rbx, rbp, r10, r11, r12, r13, r14, r15, ymm0-3
         */
        .macro  GEMM    pR, rR, qR, Xsrc, Ysrc, Zsrc

        movq    \Xsrc, %r13             /* r13 -> current row of X   */
        movq    \Ysrc, %r14             /* r14 -> current row of Y   */
        movq    \Zsrc, %r12             /* r12 -> base of Z          */
        movq    \qR, %r11
        shlq    $3, %r11                /* r11 = 8*q  (row bytes)    */

        xorq    %rbx, %rbx              /* i = 0                     */
.Lrow\@:
        cmpq    %rbx, \pR               /* while (i < p)             */
        jle     .Lrowdone\@

        movq    %r11, %r10
        andq    $-32, %r10              /* r10 = (q & -4) * 8        */

        /* ---- zero row i of X (contents are undefined) ---- */
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %rax, %rax              /* byte offset               */
.Lzv\@:
        cmpq    %rax, %r10
        jle     .Lzs\@
        vmovupd %ymm3, (%r13,%rax)
        addq    $32, %rax
        jmp     .Lzv\@
.Lzs\@:
        cmpq    %rax, %r11
        jle     .Lzd\@
        movq    $0, (%r13,%rax)
        addq    $8, %rax
        jmp     .Lzs\@
.Lzd\@:

        movq    %r12, %r15              /* r15 -> current row of Z   */
        xorq    %rbp, %rbp              /* k = 0                     */
.Lk\@:
        cmpq    %rbp, \rR               /* while (k < r)             */
        jle     .Lkdone\@

        vbroadcastsd (%r14,%rbp,8), %ymm0       /* y = Y[i][k]     */

        xorq    %rax, %rax
.Ljv\@:
        cmpq    %rax, %r10              /* j += 4 over row           */
        jle     .Ljs\@
        vmovupd (%r15,%rax), %ymm1              /* Z[k][j..]       */
        vmovupd (%r13,%rax), %ymm2              /* X[i][j..]       */
        vmulpd  %ymm0, %ymm1, %ymm1             /* y * z           */
        vaddpd  %ymm1, %ymm2, %ymm2             /* + x             */
        vmovupd %ymm2, (%r13,%rax)
        addq    $32, %rax
        jmp     .Ljv\@
.Ljs\@:
        cmpq    %rax, %r11              /* scalar tail               */
        jle     .Lknext\@
        vmovsd  (%r15,%rax), %xmm1
        vmovsd  (%r13,%rax), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rax)
        addq    $8, %rax
        jmp     .Ljs\@
.Lknext\@:
        addq    %r11, %r15              /* next row of Z             */
        addq    $1, %rbp
        jmp     .Lk\@
.Lkdone\@:

        addq    %r11, %r13              /* next row of X             */
        leaq    (,\rR,8), %r10          /* 8*r                       */
        addq    %r10, %r14              /* next row of Y             */
        addq    $1, %rbx
        jmp     .Lrow\@
.Lrowdone\@:
        .endm


        .globl  mm3
        .type   mm3, @function
mm3:
        /* save callee-saved registers (48 bytes) */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* stack args now: A=56, B=64, F=72, C=80, D=88, G=96 (%rsp) */

        /* E = A * B : (ni x nk)(nk x nj) = ni x nj */
        GEMM    %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

        /* F = C * D : (nj x nm)(nm x nl) = nj x nl */
        GEMM    %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

        /* G = E * F : (ni x nj)(nj x nl) = ni x nl */
        GEMM    %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section        .note.GNU-stack,"",@progbits
