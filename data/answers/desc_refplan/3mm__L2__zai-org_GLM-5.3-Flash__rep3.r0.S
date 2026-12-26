# mm3: G = (A*B)*(C*D)
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V: ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8, E=r9,
#           A=8(%rsp), B=16(%rsp), F=24(%rsp), C=32(%rsp),
#           D=40(%rsp), G=48(%rsp) on entry.

    .text
    .globl mm3
    .type  mm3, @function

# MATMUL ptrX, ptrY, ptrZ, regP, regR, regQ
#   computes X = Y * Z, X p x q, Y p x r, Z r x q (row major),
#   with p in regP, r in regR, q in regQ (all preserved).
#   Register roles:
#     rbx = row index i
#     r13 = pointer to row i of X (advances 8*q per i)
#     r14 = pointer to row i of Y (advances 8*r per i)
#     rbp = inner index k
#     r15 = pointer to current row of Z (advances 8*q per k)
#     r12 = base of Z
#     rax = column index j
#     r10 = q & -4 (vector loop bound)
#     ymm0 = broadcast of Y[i][k], ymm1/ymm2 = temporaries
.macro MATMUL ptrX, ptrY, ptrZ, regP, regR, regQ
    movq    \ptrZ, %r12
    movq    \ptrX, %r13
    movq    \ptrY, %r14
    movq    \regQ, %r10
    andq    $-4, %r10
    xorl    %ebx, %ebx
9:
    # ---- zero row i of X (contents undefined) ----
    xorl    %eax, %eax
8:
    cmpq    %r10, %rax
    jae     7f
    vxorps  %ymm1, %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     8b
7:
    cmpq    \regQ, %rax
    jae     6f
    vxorps  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     7b
6:
    # ---- X[i][j] += sum_k Y[i][k] * Z[k][j] ----
    xorl    %ebp, %ebp
    movq    %r12, %r15
5:
    cmpq    \regR, %rbp
    jae     3f
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax
4:
    cmpq    %r10, %rax
    jae     2f
    vmovups (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     4b
2:
    cmpq    \regQ, %rax
    jae     1f
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     2b
1:
    leaq    (%r15,\regQ,8), %r15
    incq    %rbp
    jmp     5b
3:
    leaq    (%r13,\regQ,8), %r13
    leaq    (%r14,\regR,8), %r14
    incq    %rbx
    cmpq    \regP, %rbx
    jb      9b
.endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # now A=56(%rsp), B=64(%rsp), F=72(%rsp),
    #     C=80(%rsp), D=88(%rsp), G=96(%rsp)

    # E = A * B   (p = ni, r = nk, q = nj)
    MATMUL  %r9, 56(%rsp), 64(%rsp), %rdi, %rdx, %rsi

    # F = C * D   (p = nj, r = nm, q = nl)
    MATMUL  72(%rsp), 80(%rsp), 88(%rsp), %rsi, %r8, %rcx

    # G = E * F   (p = ni, r = nj, q = nl)
    MATMUL  96(%rsp), %r9, 72(%rsp), %rdi, %rsi, %rcx

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size mm3, .-mm3
