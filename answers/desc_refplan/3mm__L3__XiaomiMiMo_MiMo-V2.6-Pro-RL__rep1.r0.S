/*
 * mm3 :  G = (A * B) * (C * D)
 *
 *   A : ni x nk   B : nk x nj      ->  E = A * B   : ni x nj
 *   C : nj x nm   D : nm x nl      ->  F = C * D   : nj x nl
 *   E : ni x nj   F : nj x nl      ->  G = E * F   : ni x nl
 *
 * All matrices are row-major: element (i,j) of a matrix with c columns
 * lives at index i*c + j.  E and F are used as scratch space.
 *
 * Registers (System V):  rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
 * stack on entry:  8 = A, 16 = B, 24 = F, 32 = C, 40 = D, 48 = G
 * after pushing rbx,rbp,r12,r13,r14,r15 (48 bytes):
 *                  56 = A, 64 = B, 72 = F, 80 = C, 88 = D, 96 = G
 */

/*
 * prod: generic kernel for  X = Y * Z
 *   X : p x q   Y : p x r   Z : r x q
 *   Xsrc/Ysrc/Zsrc : operands holding the base pointer of X / Y / Z
 *   PREG           : register holding p  (rows)
 *   RREG           : register holding r  (inner dimension)
 *   QREG           : register holding q  (columns)
 *
 * rbx  = row counter, r13 = row pointer into X,
 * r14  = running pointer into Y, r12 = base of Z, r15 = row pointer into Z,
 * rbp  = k counter, rax = column index, r10 = q & ~3.
 * ymm3 = 0.0, ymm0 = broadcast of Y[i][k], ymm1/ymm2 = temporaries.
 */
        .macro prod Xsrc, Ysrc, Zsrc, PREG, RREG, QREG

        movq    \Xsrc, %r13             /* row pointer into X          */
        movq    \Ysrc, %r14             /* running pointer into Y      */
        movq    \Zsrc, %r12             /* base of Z                   */
        movq    \QREG, %r10             /* r10 = q & ~3 (vector part)  */
        andq    $-4, %r10
        movq    \PREG, %rbx             /* row counter                 */

        testq   %rbx, %rbx
        jz      .Lrowend\@

.Lrow\@:
        movq    %r12, %r15              /* r15 -> row k of Z           */

        /* ---------- clear row i of X (contents undefined) ---------- */
        xorq    %rax, %rax
        cmpq    %r10, %rax
        jae     .Lzscalar\@
.Lzvec\@:
        vmovupd %ymm3, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lzvec\@
.Lzscalar\@:
        cmpq    \QREG, %rax
        jae     .Lzdone\@
.Lzsc\@:
        movq    $0, (%r13,%rax,8)
        incq    %rax
        cmpq    \QREG, %rax
        jb      .Lzsc\@
.Lzdone\@:

        /* ---------- X[i][*] = sum_k Y[i][k] * Z[k][*]  ---------- */
        movq    \RREG, %rbp             /* k counter                  */
.Lk\@:
        testq   %rbp, %rbp
        jz      .Lkend\@

        vbroadcastsd (%r14), %ymm0      /* Y[i][k] in all lanes       */
        addq    $8, %r14                /* next element of row i of Y */

        xorq    %rax, %rax
        cmpq    %r10, %rax
        jae     .Lcscalar\@
.Lcvec\@:
        vmovupd (%r15,%rax,8), %ymm1    /* Z[k][j..j+3]               */
        vmulpd  %ymm1, %ymm0, %ymm1
        vmovupd (%r13,%rax,8), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm2
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lcvec\@

.Lcscalar\@:
        cmpq    \QREG, %rax
        jae     .Lcdone\@
.Lcsc\@:
        vmovsd  (%r15,%rax,8), %xmm1    /* tail columns               */
        vmulsd  %xmm1, %xmm0, %xmm1
        vmovsd  (%r13,%rax,8), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm2
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        cmpq    \QREG, %rax
        jb      .Lcsc\@
.Lcdone\@:

        leaq    (%r15,\QREG,8), %r15    /* next row of Z              */
        decq    %rbp
        jnz     .Lk\@
.Lkend\@:

        leaq    (%r13,\QREG,8), %r13    /* next row of X              */
        decq    %rbx
        jnz     .Lrow\@

.Lrowend\@:
        .endm


        .text
        .p2align 4
        .globl mm3
        .type mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vpxor   %ymm3, %ymm3, %ymm3     /* constant 0.0 */

        /* E = A * B :  E(ni x nj) = A(ni x nk) * B(nk x nj)
           p = ni (rdi), r = nk (rdx), q = nj (rsi)                     */
        prod    %r9, 56(%rsp), 64(%rsp), %rdi, %rdx, %rsi

        /* F = C * D :  F(nj x nl) = C(nj x nm) * D(nm x nl)
           p = nj (rsi), r = nm (r8), q = nl (rcx)                      */
        prod    72(%rsp), 80(%rsp), 88(%rsp), %rsi, %r8, %rcx

        /* G = E * F :  G(ni x nl) = E(ni x nj) * F(nj x nl)
           p = ni (rdi), r = nj (rsi), q = nl (rcx)                     */
        prod    96(%rsp), %r9, 72(%rsp), %rdi, %rsi, %rcx

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size mm3, .-mm3
