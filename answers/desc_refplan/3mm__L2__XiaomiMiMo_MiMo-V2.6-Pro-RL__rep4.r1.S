/*
 * mm3: G = (A*B)*(C*D)
 *
 *   A : ni x nk      B : nk x nj      ->  E = A*B   : ni x nj  (scratch)
 *   C : nj x nm      D : nm x nl      ->  F = C*D   : nj x nl  (scratch)
 *   E : ni x nj      F : nj x nl      ->  G = E*F   : ni x nl  (output)
 *
 * All matrices row-major. System V AMD64 ABI, GNU assembler, AT&T syntax.
 *
 * Register allocation used by the "mmprod" macro for one product X = Y*Z
 * (X is p x q, Y is p x r, Z is r x q):
 *   \pr = p (rows), \rr = r (inner), \qr = q (columns)   (size registers)
 *   r13 = pointer to current row of X     (advances by 8*q per row)
 *   r14 = pointer into current row of Y   (advances by 8 per k, so it lands
 *                                          on the next row after the k loop)
 *   r12 = base pointer of Z (constant)
 *   r15 = pointer to current row of Z     (r12 + k*8*q, reset per row)
 *   rbx = i, rbp = k, rax = j
 *   r10 = q & -4  (length of the vector part of a row; 0 when q < 4)
 *
 * NOTE: the vector loops must be bounded by r10 (NOT by q): a 4-wide
 * load/store is legal only while j + 4 <= q, i.e. j < r10.  When q < 4
 * we have r10 == 0 and everything is done by the scalar tails.
 */

        .text
        .globl  mm3
        .type   mm3, @function

/* ------------------------------------------------------------------ */
/* mmprod pr, rr, qr : X = Y*Z for one full triple-loop product        */
/* ------------------------------------------------------------------ */
        .macro  mmprod pr, rr, qr

        xorl    %ebx, %ebx                  /* i = 0                      */
9:
        /* ---- zero row i of X  (X has undefined contents) ---- */
        vxorpd  %ymm4, %ymm4, %ymm4
        xorl    %eax, %eax                  /* j = 0                      */
        cmpq    %r10, %rax                  /* vector part: j < r10       */
        jae     2f
1:
        vmovupd %ymm4, (%r13,%rax,8)        /* X[i][j..j+3] = 0            */
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      1b
2:                                          /* scalar zero tail            */
        cmpq    \qr, %rax
        jae     3f
        movq    $0, (%r13,%rax,8)
        incq    %rax
        jmp     2b
3:
        /* ---- accumulate X[i][j] += Y[i][k]*Z[k][j] over k ---- */
        movq    %r12, %r15                  /* Z row pointer = Z base      */
        xorl    %ebp, %ebp                  /* k = 0                       */
        cmpq    \rr, %rbp
        jae     8f
4:
        vbroadcastsd (%r14), %ymm0          /* ymm0 = Y[i][k] (x4)         */
        addq    $8, %r14                    /* next element of row i of Y  */
        xorl    %eax, %eax
        cmpq    %r10, %rax
        jae     6f
5:                                          /* 4-wide column loop          */
        vmovupd (%r13,%rax,8), %ymm1        /* x                           */
        vmovupd (%r15,%rax,8), %ymm2        /* z                           */
        vmulpd  %ymm0, %ymm2, %ymm3         /* v*z                         */
        vaddpd  %ymm3, %ymm1, %ymm1         /* x + v*z                     */
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      5b
6:                                          /* scalar column tail          */
        cmpq    \qr, %rax
        jae     7f
        vmovsd  (%r13,%rax,8), %xmm1        /* x                           */
        vmovsd  (%r15,%rax,8), %xmm2        /* z                           */
        vmulsd  %xmm2, %xmm0, %xmm2         /* v*z                         */
        vaddsd  %xmm2, %xmm1, %xmm1         /* x + v*z                     */
        vmovsd  %xmm1, (%r13,%rax,8)
        incq    %rax
        jmp     6b
7:
        leaq    (%r15,\qr,8), %r15          /* next row of Z               */
        incq    %rbp
        cmpq    \rr, %rbp
        jb      4b
8:
        leaq    (%r13,\qr,8), %r13          /* next row of X               */
        incq    %rbx
        cmpq    \pr, %rbx
        jb      9b

        .endm

/* ------------------------------------------------------------------ */
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack arguments after the 6 pushes:
             A  = 56(%rsp), B = 64(%rsp), F = 72(%rsp),
             C  = 80(%rsp), D = 88(%rsp), G = 96(%rsp)
           sizes stay in rdi(ni) rsi(nj) rdx(nk) rcx(nl) r8(nm),
           E stays in r9. */

        /* -------------------- E = A * B -------------------- */
        /* p = ni (%rdi), r = nk (%rdx), q = nj (%rsi)        */
        movq    56(%rsp), %r14              /* Y = A           */
        movq    64(%rsp), %r12              /* Z = B           */
        movq    %r9, %r13                   /* X = E           */
        movq    %rsi, %r10
        andq    $-4, %r10                   /* q & -4          */
        mmprod  %rdi, %rdx, %rsi

        /* -------------------- F = C * D -------------------- */
        /* p = nj (%rsi), r = nm (%r8), q = nl (%rcx)         */
        movq    80(%rsp), %r14              /* Y = C           */
        movq    88(%rsp), %r12              /* Z = D           */
        movq    72(%rsp), %r13              /* X = F           */
        movq    %rcx, %r10
        andq    $-4, %r10
        mmprod  %rsi, %r8, %rcx

        /* -------------------- G = E * F -------------------- */
        /* p = ni (%rdi), r = nj (%rsi), q = nl (%rcx)        */
        movq    %r9, %r14                   /* Y = E           */
        movq    72(%rsp), %r12              /* Z = F           */
        movq    96(%rsp), %r13              /* X = G           */
        movq    %rcx, %r10
        andq    $-4, %r10
        mmprod  %rdi, %rsi, %rcx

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
