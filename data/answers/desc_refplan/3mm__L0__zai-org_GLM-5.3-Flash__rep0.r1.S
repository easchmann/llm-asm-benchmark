# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes E = A*B, F = C*D, G = E*F using AVX (256-bit, separate
# multiply and add). E and F are used as scratch, G is written.
# GNU assembler, AT&T syntax, System V AMD64 ABI.

    .text
    .globl mm3

# MATMUL P, Q, R, X, Y, Z
#
# Generic triple loop computing X = Y * Z  (X is P x Q, Y is P x R,
# Z is R x Q), all row-major.
#
# Register usage (per plan):
#   rbx : remaining row count (row index i)
#   r13 : row i of X, advanced by 8*Q per i
#   r14 : row i of Y, advanced by 8*R per i
#   r15 : current row of Z, advanced by 8 per k
#   r12 : start of Z
#   rbp : inner k index
#   rax : column index j
#   r10 : Q & -4 (vector part width)
#   ymm0: broadcast of Y[i][k]; ymm1, ymm2 temporaries
#
# Clobbers rbx, rbp, rax, r10-r15 and xmm/ymm registers.
# Preserves the argument registers rdi, rsi, rdx, rcx, r8, r9.
.macro MATMUL P, Q, R, X, Y, Z
    movq    \P, %rbx                 # p (number of rows of X / Y)
    movq    \Q, %rax
    andq    $-4, %rax
    movq    %rax, %r10               # r10 = q & -4
    movq    \X, %r13                 # X base pointer
    movq    \Y, %r14                 # Y base pointer
    movq    \Z, %r12                 # Z base pointer
1:
    # ---- zero row i of X ----
    vxorps  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax
2:
    cmpq    %r10, %rax
    jae     3f
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     2b
3:
    cmpq    \Q, %rax                 # scalar tail
    jae     4f
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     3b
4:
    # ---- k loop: X[i][j] += Y[i][k] * Z[k][j] ----
    xorl    %ebp, %ebp               # k = 0
    movq    %r12, %r15               # Z row pointer restarts each i
5:
    cmpq    \R, %rbp
    jae     9f                       # k == r, row i done
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax               # j = 0
6:
    cmpq    %r10, %rax
    jae     7f
    # vector body: 4 doubles at a time; accumulator kept in memory
    vmovups (%r13,%rax,8), %ymm1    # X[i][j..j+3]
    vmovups (%r15,%rax,8), %ymm2    # Z[k][j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     6b
7:
    cmpq    \Q, %rax                 # scalar tail
    jae     8f
    vmovsd  (%r13,%rax,8), %xmm1
    vmovsd  (%r15,%rax,8), %xmm2
    vmulpd  %xmm0, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     7b
8:
    incq    %rbp                     # k++
    addq    $8, %r15                 # next row of Z
    jmp     5b
9:
    # advance Y row pointer by 8*r and X row pointer by 8*q
    movq    \R, %rax
    salq    $3, %rax
    addq    %rax, %r14
    movq    \Q, %rax
    salq    $3, %rax
    addq    %rax, %r13
    decq    %rbx
    jnz     1b
.endm

mm3:
    # Integer args: ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8, E=r9
    # Stack args (at entry, above return address):
    #   A=8(%rsp), B=16(%rsp), F=24(%rsp), C=32(%rsp), D=40(%rsp), G=48(%rsp)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # After 6 pushes (48 bytes), stack args moved up by 48:
    #   A=56(%rsp), B=64(%rsp), F=72(%rsp), C=80(%rsp), D=88(%rsp), G=96(%rsp)

    # E = A * B : p=ni, r=nk, q=nj
    MATMUL  %rdi, %rsi, %rdx, %r9, 56(%rsp), 64(%rsp)

    # F = C * D : p=nj, r=nm, q=nl   (after E is complete)
    MATMUL  %rsi, %rcx, %r8, 72(%rsp), 80(%rsp), 88(%rsp)

    # G = E * F : p=ni, r=nj, q=nl
    MATMUL  %rdi, %rcx, %rsi, 96(%rsp), %r9, 72(%rsp)

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
