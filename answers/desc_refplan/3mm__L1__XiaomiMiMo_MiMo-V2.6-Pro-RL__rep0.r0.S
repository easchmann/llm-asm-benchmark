/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G);
 *
 * System V AMD64: ni=%rdi  nj=%rsi  nk=%rdx  nl=%rcx  nm=%r8  E=%r9
 * stack: A=8(%rsp) B=16(%rsp) F=24(%rsp) C=32(%rsp) D=40(%rsp) G=48(%rsp)
 *
 * Three products are evaluated, each with the loop nest
 *   for i = 0..p-1
 *       zero row i of X
 *       for k = 0..r-1
 *           y = Y[i][k]
 *           for j = 0..q-1
 *               X[i][j] += y * Z[k][j]
 * where X = Y * Z, Y is p x r (stride r), Z is r x q (stride q), X is p x q
 * (stride q).
 *
 * 1. E = A * B : p = ni, r = nk, q = nj
 * 2. F = C * D : p = nj, r = nm, q = nl
 * 3. G = E * F : p = ni, r = nj, q = nl
 */

        .text

/*
 * MMUL X, Y, Z, LP, LR, LQ, T
 *   X   : destination  (pointer: register or memory)
 *   Y   : left operand (pointer: register or memory)
 *   Z   : right operand(pointer: register or memory)
 *   LP  : register holding p
 *   LR  : register holding r
 *   LQ  : register holding q
 *   T   : unique tag of this expansion
 */
        .macro  MMUL X, Y, Z, LP, LR, LQ, T

        movq    \X, %r13              /* row pointer of X                */
        movq    \Y, %r14              /* row pointer of Y                */
        movq    \Z, %r12              /* base of Z                       */
        movq    \LQ, %r10
        andq    $-4, %r10             /* r10 = 4*(q/4), vector element limit */
        xorq    %rbx, %rbx            /* i = 0                           */

        .p2align 4
.Lrow\T:
        cmpq    \LP, %rbx
        jge     .Ldone\T

        /* zero row i of X (contents are undefined on entry) */
        xorq    %rax, %rax
        vxorpd  %ymm3, %ymm3, %ymm3
.Lzvec\T:
        cmpq    %r10, %rax
        jge     .Lzsc\T
        vmovupd %ymm3, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lzvec\T
.Lzsc\T:
        cmpq    \LQ, %rax
        jge     .Lkin\T
        movq    $0, (%r13,%rax,8)
        incq    %rax
        jmp     .Lzsc\T

        /* accumulate row i of X */
.Lkin\T:
        xorq    %rbp, %rbp            /* k = 0                           */
        movq    %r12, %r15            /* current row of Z                */
        .p2align 4
.Lk\T:
        cmpq    \LR, %rbp
        jge     .Lnxt\T

        vbroadcastsd (%r14,%rbp,8), %ymm0      /* ymm0 = Y[i][k]        */

        xorq    %rax, %rax
        .p2align 4
.Ljv\T:
        cmpq    %r10, %rax
        jge     .Ljs\T
        vmovupd (%r15,%rax,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1            /* ymm1 = Z[k][j..j+3]*y */
        vmovupd (%r13,%rax,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Ljv\T
.Ljs\T:
        cmpq    \LQ, %rax
        jge     .Lnk\T
        vmovsd  (%r15,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r13,%rax,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        jmp     .Ljs\T

.Lnk\T:
        incq    %rbp
        leaq    (%r15,\LQ,8), %r15            /* next row of Z         */
        jmp     .Lk\T

.Lnxt\T:
        leaq    (\LQ,\LQ,8), %rax             /* avoid, just advance:  */
        leaq    (%r13,\LQ,8), %r13            /* next row of X         */
        leaq    (%r14,\LR,8), %r14            /* next row of Y         */
        incq    %rbx
        jmp     .Lrow\T

.Ldone\T:
        .endm

        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* E = A * B,  E: ni x nj,  A: ni x nk (stride nk),  B: nk x nj */
        MMUL    %r9, 56(%rsp), 64(%rsp), %rdi, %rdx, %rsi, 1

        /* F = C * D,  F: nj x nl,  C: nj x nm (stride nm),  D: nm x nl */
        MMUL    72(%rsp), 80(%rsp), 88(%rsp), %rsi, %r8, %rcx, 2

        /* G = E * F,  G: ni x nl,  E: ni x nj (stride nj),  F: nj x nl */
        MMUL    96(%rsp), %r9, 72(%rsp), %rdi, %rsi, %rcx, 3

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
