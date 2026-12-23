/*  mm3.S - G = (A*B)(C*D) using E and F as scratch.

    void mm3(long ni, long nj, long nk, long nl, long nm,
             double *E, const double *A, const double *B,
             double *F, const double *C, const double *D, double *G);

    System V AMD64, GNU assembler, AT&T syntax.
    Uses AVX/AVX2 (no AVX-512, no FMA: separate mul/add, packed double).
*/

    .text
    .globl  mm3
    .type   mm3, @function

/*  MM p, r, q, Xsrc, Ysrc, Zsrc
    Computes X (p x q) = Y (p x r) * Z (r x q), row-major doubles.
    Register contract:
      rbx = remaining row count, rax = column index j, rbp = inner index k
      r10 = q & -4 (vector column bound),
      r12 = Z base, r13 = row pointer X, r14 = row pointer Y, r15 = row pointer Z
      ymm0 = broadcast of Y[i][k], ymm1/ymm2 temporaries.
    Only the registers above (all caller-saved or saved by mm3) are modified;
    the argument registers p/r/q and the source pointers are preserved.  */
.macro  MMUL  p, r, q, Xsrc, Ysrc, Zsrc
    movq    \Xsrc, %r13              /* row pointer of X           */
    movq    \Ysrc, %r14              /* row pointer of Y           */
    movq    \Zsrc, %r12              /* base of Z                  */
    movq    \p, %rbx                 /* row counter                */
    movq    \q, %r10
    andq    $-4, %r10                /* number of vector columns   */
1:                                   /* ---- row i loop ----       */
    vxorpd  %ymm2, %ymm2, %ymm2      /* row of X must be zeroed    */
    xorl    %eax, %eax
2:  cmpq    %r10, %rax               /* vector zeroing, 4 at a time*/
    jae     3f
    vmovups %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     2b
3:  cmpq    \q, %rax                 /* scalar zeroing of the tail */
    jae     4f
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     3b
4:  movq    %r12, %r15               /* r15 = row k of Z, per row i*/
    xorl    %ebp, %ebp               /* k = 0                      */
5:  vbroadcastsd (%r14), %ymm0      /* ymm0 = Y[i][k]             */
    addq    $8, %r14                 /* advance to next Y element  */
    xorl    %eax, %eax
6:  cmpq    %r10, %rax               /* vector part: 4 doubles     */
    jae     7f
    vmovups (%r15,%rax,8), %ymm1     /* Z[k][j..j+3]               */
    vmulpd  %ymm1, %ymm0, %ymm2      /* Y[i][k] * Z[k][j..j+3]     */
    vaddpd  (%r13,%rax,8), %ymm2, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     6b
7:  cmpq    \q, %rax                 /* scalar tail                */
    jae     8f
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     7b
8:  lea     (%r15,\q,8), %r15        /* next row of Z              */
    incq    %rbp
    cmpq    \r, %rbp                 /* while k < r                */
    jl      5b
    lea     (%r13,\q,8), %r13        /* r14 advanced 8*r by k loop */
    decq    %rbx                     /* next row of X and Y        */
    jnz     1b
.endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

/*  Argument registers:
    ni=%rdi  nj=%rsi  nk=%rdx  nl=%rcx  nm=%r8  E=%r9
    Stack arguments (after 6 pushes + return address):
    A=56(%rsp)  B=64(%rsp)  F=72(%rsp)  C=80(%rsp)  D=88(%rsp)  G=96(%rsp) */

    /*  E = A * B : p = ni, r = nk, q = nj  */
    MMUL    %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    /*  F = C * D : p = nj, r = nm, q = nl  */
    MMUL    %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    /*  G = E * F : p = ni, r = nj, q = nl  */
    MMUL    %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm3, .-mm3
