#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G);
#
# x86-64, System V ABI, GNU assembler (AT&T syntax), AVX only (no AVX-512).
#
# Argument registers: ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8, E=r9
# Stack arguments at entry: A=8(%rsp), B=16(%rsp), F=24(%rsp),
#                           C=32(%rsp), D=40(%rsp), G=48(%rsp)
# After the six pushes below (48 bytes) they are at:
#                           A=56(%rsp), B=64(%rsp), F=72(%rsp),
#                           C=80(%rsp), D=88(%rsp), G=96(%rsp)
#
# Generic product loop (X = Y * Z : X is p x q, Y is p x r, Z is r x q, row major):
#
#   r13 = ptr to current row of X          rbx = rows left
#   r14 = ptr to current row of Y          rbp = inner index k
#   r12 = ptr to Z base                    r15 = ptr to current row of Z
#   rax = column index j                   r10 = q & -4  (vector extent)
#   ymm0 = broadcast of Y[i][k]            ymm1/ymm2 = temporaries
#
# The size registers rdi/rsi/rdx/rcx/r8 and r9 are preserved for the
# whole sequence, so each product can use them directly.
#

        .text

        .macro  MMUL    Xptr, Yptr, Zptr, P, R, Q

        movq    \Xptr, %r13              # X row pointer
        movq    \Yptr, %r14              # Y row pointer
        movq    \Zptr, %r12              # Z base pointer
        movq    \P, %rbx                 # rows remaining

.Lmrow\@:
        movq    %r12, %r15               # Z row pointer for k = 0

        movq    \Q, %r10                 # q & -4
        andq    $-4, %r10

        # ---- zero the row of X ------------------------------
        xorq    %rax, %rax
        vxorpd  %ymm2, %ymm2, %ymm2
.Lmzv\@:
        cmpq    %r10, %rax
        jge     .Lmzs\@
        vmovupd %ymm2, (%r13, %rax, 8)
        addq    $4, %rax
        jmp     .Lmzv\@
.Lmzs\@:
        cmpq    \Q, %rax
        jge     .Lmzd\@
        vmovsd  %xmm2, (%r13, %rax, 8)
        incq    %rax
        jmp     .Lmzs\@
.Lmzd\@:

        # ---- k loop -----------------------------------------
        xorq    %rbp, %rbp
.Lmk\@:
        cmpq    \R, %rbp
        jge     .Lmkend\@

        vbroadcastsd (%r14, %rbp, 8), %ymm0     # Y[i][k] -> ymm0 / xmm0

        xorq    %rax, %rax
.Lmj\@:
        cmpq    %r10, %rax
        jge     .Lmjt\@
        vmovupd (%r15, %rax, 8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r13, %rax, 8), %ymm1, %ymm1
        vmovupd %ymm1, (%r13, %rax, 8)
        addq    $4, %rax
        jmp     .Lmj\@
.Lmjt\@:
        cmpq    \Q, %rax
        jge     .Lmknext\@
        vmovsd  (%r15, %rax, 8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r13, %rax, 8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r13, %rax, 8)
        incq    %rax
        jmp     .Lmjt\@
.Lmknext\@:
        incq    %rbp
        leaq    (%r15, \Q, 8), %r15       # next row of Z
        jmp     .Lmk\@
.Lmkend\@:

        leaq    (%r13, \Q, 8), %r13       # next row of X
        leaq    (%r14, \R, 8), %r14       # next row of Y
        decq    %rbx
        jnz     .Lmrow\@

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

        # ----- E = A * B :  E is ni x nj, A is ni x nk, B is nk x nj -----
        MMUL    %r9, 56(%rsp), 64(%rsp), %rdi, %rdx, %rsi

        # ----- F = C * D :  F is nj x nl, C is nj x nm, D is nm x nl -----
        MMUL    72(%rsp), 80(%rsp), 88(%rsp), %rsi, %r8, %rcx

        # ----- G = E * F :  G is ni x nl, E is ni x nj, F is nj x nl -----
        MMUL    96(%rsp), %r9, 72(%rsp), %rdi, %rsi, %rcx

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
