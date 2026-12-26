# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Computes G = (A*B) * (C*D).  E = A*B (ni x nj) and F = C*D (nj x nm)
# are used as scratch; G (ni x nl) is the output.
#
# Layout: A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl.
# All matrices row-major doubles: element (i,j) at i*cols + j.

    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------
# MMUL PREG, RREG, QREG, XSRC, YSRC, ZSRC
#
# Computes X = Y * Z, where X is p x q, Y is p x r, Z is r x q.
#   p in register \PREG, r in \RREG, q in \QREG (all preserved).
#   \XSRC, \YSRC, \ZSRC give X, Y, Z bases (register or stack operand).
#
# Register usage inside the nest:
#   rbx = row index i
#   r13 = current row of X (advances 8*q per i)
#   r14 = current row of Y (advances 8*r per i)
#   rbp = inner index k  (borrowed as the zeroing pointer before the
#         k loop, which re-initializes it to 0)
#   r15 = current row of Z (resets to Z each i, advances 8*q per k)
#   r12 = base of Z
#   rax = column index j
#   r11 = q*8 (row stride of X and Z)
#   r10 = q & -4 (vector-part length)
#   ymm0 = broadcast of Y[i][k]; ymm1, ymm2 temporaries; ymm3 = 0
# Clobbers: rax, rbx, rbp, r10-r15, ymm0-ymm3.
# ---------------------------------------------------------------------
    .macro  MMUL PREG, RREG, QREG, XSRC, YSRC, ZSRC
    movq    \XSRC, %r13                 # r13 = row 0 of X
    movq    \YSRC, %r14                 # r14 = row 0 of Y
    movq    \ZSRC, %r12                 # r12 = Z base
    movq    \QREG, %r11
    shlq    $3, %r11                    # r11 = q*8
    movq    \QREG, %r10
    andq    $-4, %r10                   # r10 = q & -4
    xorl    %ebx, %ebx                  # i = 0
1:  # ---- zero row i of X (its contents are undefined) ----
    movq    %r13, %rbp                  # rbp = zeroing pointer
    xorl    %eax, %eax                  # j = 0
2:  cmpq    %r10, %rax                  # vector part: j < r10
    jae     3f
    vmovups %ymm3, (%rbp)
    addq    $32, %rbp
    addq    $4, %rax
    jmp     2b
3:  cmpq    \QREG, %rax                 # scalar tail: j < q
    jae     5f
    vmovsd  %xmm3, (%rbp)
    addq    $8, %rbp
    incq    %rax
    jmp     3b
5:  # ---- k loop: X[i][j] += Y[i][k] * Z[k][j] ----
    xorl    %ebp, %ebp                  # k = 0
    movq    %r12, %r15                  # r15 = row 0 of Z
6:  vbroadcastsd (%r14,%rbp,8), %ymm0 # ymm0 = Y[i][k]
    xorl    %eax, %eax                  # j = 0
7:  cmpq    %r10, %rax                  # vector part: j < r10
    jae     8f
    vmovups (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     7b
8:  cmpq    \QREG, %rax                 # scalar tail: j < q
    jae     9f
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     8b
9:  addq    %r11, %r15                  # next row of Z
    incq    %rbp
    cmpq    \RREG, %rbp
    jb      6b
    # ---- advance to next row ----
    addq    %r11, %r13                  # next row of X (+8*q)
    movq    \RREG, %rax
    shlq    $3, %rax
    addq    %rax, %r14                  # next row of Y (+8*r)
    incq    %rbx
    cmpq    \PREG, %rbx
    jb      1b
    .endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ni=%rdi  nj=%rsi  nk=%rdx  nl=%rcx  nm=%r8  E=%r9
    # Stack after 6 pushes (return address at entry-(rsp)+0):
    #   A=56(%rsp)  B=64(%rsp)  F=72(%rsp)  C=80(%rsp)
    #   D=88(%rsp)  G=96(%rsp)
    vxorps  %ymm3, %ymm3, %ymm3         # ymm3 = zero for clearing rows

    # E = A * B : p=ni, r=nk, q=nj
    MMUL    "%rdi", "%rdx", "%rsi", "%r9", "56(%rsp)", "64(%rsp)"

    # F = C * D : p=nj, r=nm, q=nl
    MMUL    "%rsi", "%r8", "%rcx", "72(%rsp)", "80(%rsp)", "88(%rsp)"

    # G = E * F : p=ni, r=nj, q=nl
    MMUL    "%rdi", "%rsi", "%rcx", "96(%rsp)", "%r9", "72(%rsp)"

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm3, .-mm3
