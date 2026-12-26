/* mm3.S -- G = (A*B) * (C*D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * E(ni x nj) = A(ni x nk) * B(nk x nj)
 * F(nj x nl) = C(nj x nm) * D(nm x nl)
 * G(ni x nl) = E(ni x nj) * F(nj x nl)
 *
 * GNU assembler, AT&T syntax, System V AMD64, AVX (256-bit, no AVX-512).
 *
 * Register args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 * Stack args   : A B F C D G (first stack arg at 8(%rsp) on entry)
 */

    .text
    .globl  mm3
    .type   mm3, @function
    .p2align 4

/* after prologue (6 pushes + sub $64):
 *   0(%rsp)=ni  8(%rsp)=nj  16(%rsp)=nk  24(%rsp)=nl  32(%rsp)=nm  40(%rsp)=E
 * 120(%rsp)=A 128(%rsp)=B 136(%rsp)=F 144(%rsp)=C 152(%rsp)=D 160(%rsp)=G
 */

/* MUL3 out, X, Y, n1, n2, n3
 *   out(n1 x n2) = X(n1 x n3) * Y(n3 x n2)
 * For each row i of out:
 *   - zero the row
 *   - for each k: broadcast X[i][k] and do out_row += a * Y_row  (axpy)
 * Inner (j) loop is vectorized 4-wide with a scalar tail.
 * Clobbers: rax, rcx, rbx, rbp, r12-r15, xmm0-3/ymm0-3.
 */
    .macro MUL3 out, X, Y, n1, n2, n3
    movq    \out, %r14              /* r14 = out row base (advances by n2*8) */
    movq    \X,   %r13              /* r13 = X  row base (advances by n3*8) */
    xorl    %ebx, %ebx              /* i = 0 */
0:
    cmpq    \n1, %rbx
    jae     9f
    /* ---- zero output row i ---- */
    vxorps  %ymm3, %ymm3, %ymm3
    movq    \n2, %rax
    movq    %rax, %rbp              /* rbp = n2 - (n2 mod 4) */
    andq    $-4, %rbp
    xorl    %ecx, %ecx
1:
    cmpq    %rbp, %rcx
    jae     2f
    vmovups %ymm3, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     1b
2:
    cmpq    %rax, %rcx              /* scalar tail: 1..3 elements */
    jae     3f
    vmovsd  %xmm3, (%r14,%rcx,8)
    incq    %rcx
    jmp     2b
3:
    /* ---- k loop: axpy over output row ---- */
    movq    \Y, %r15                /* r15 = Y row base (advances by n2*8) */
    xorl    %r12d, %r12d
4:
    cmpq    \n3, %r12
    jae     8f
    vbroadcastsd (%r13,%r12,8), %ymm0   /* ymm0 = X[i][k] */
    xorl    %ecx, %ecx
5:
    cmpq    %rbp, %rcx
    jae     6f
    vmovupd (%r15,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd (%r14,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     5b
6:
    cmpq    \n2, %rcx               /* scalar tail */
    jae     7f
    vmovsd  (%r15,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  (%r14,%rcx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rcx,8)
    incq    %rcx
    jmp     6b
7:
    incq    %r12
    movq    \n2, %rax
    shlq    $3, %rax
    addq    %rax, %r15              /* next Y row */
    jmp     4b
8:
    incq    %rbx
    movq    \n3, %rax
    shlq    $3, %rax
    addq    %rax, %r13              /* next X row */
    movq    \n2, %rax
    shlq    $3, %rax
    addq    %rax, %r14              /* next out row */
    jmp     0b
9:
    .endm

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    /* stash register arguments */
    movq    %rdi, 0(%rsp)           /* ni */
    movq    %rsi, 8(%rsp)           /* nj */
    movq    %rdx, 16(%rsp)          /* nk */
    movq    %rcx, 24(%rsp)          /* nl */
    movq    %r8,  32(%rsp)          /* nm */
    movq    %r9,  40(%rsp)          /* E  */

    /* E = A * B      : out=E, X=A, Y=B, n1=ni, n2=nj, n3=nk */
    MUL3    40(%rsp), 120(%rsp), 128(%rsp), 0(%rsp), 8(%rsp), 16(%rsp)

    /* F = C * D      : out=F, X=C, Y=D, n1=nj, n2=nl, n3=nm */
    MUL3    136(%rsp), 144(%rsp), 152(%rsp), 8(%rsp), 24(%rsp), 32(%rsp)

    /* G = E * F      : out=G, X=E, Y=F, n1=ni, n2=nl, n3=nj */
    MUL3    160(%rsp), 40(%rsp), 136(%rsp), 0(%rsp), 24(%rsp), 8(%rsp)

    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
