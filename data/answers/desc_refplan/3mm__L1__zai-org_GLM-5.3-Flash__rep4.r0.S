# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes  E = A*B,  F = C*D,  G = E*F
# GNU assembler, AT&T syntax, x86-64 System V, AVX only (no AVX-512).

    .text
    .globl  mm3

# ---------------------------------------------------------------------------
# Macro: one full matrix multiply  X = Y * Z
#   \p_reg : register holding p (#rows of X and Y)
#   \r_reg : register holding r (#cols of Y = #rows of Z, the k dimension)
#   \q_reg : register holding q (#cols of X and Z)
#   \xsrc  : base pointer of X (memory operand or register)
#   \ysrc  : base pointer of Y
#   \zsrc  : base pointer of Z
#
# Register usage inside macro:
#   rbx  = row index i
#   r13  = &(X[i][0])          (advanced by 8*q per row)
#   r14  = &(Y[i][0])          (advanced by 8*r per row)
#   rbp  = k index
#   r15  = &(Z[k][0])          (reset to Z base each row, advanced by 8*q)
#   r12  = Z base pointer
#   rax  = column index j
#   r11  = q,  r10 = q & -4  (vector loop bound)
#   ymm0 = broadcast Y[i][k], ymm1/ymm2 = temporaries
# ---------------------------------------------------------------------------
.macro MM name, p_reg, r_reg, q_reg, xsrc, ysrc, zsrc
    movq    \q_reg, %r11            # q
    movq    %r11, %r10
    andq    $-4, %r10               # q & -4

    movq    \ysrc, %r14             # Y base = &Y[0][0]
    movq    \zsrc, %r12             # Z base

    xorl    %ebx, %ebx              # i = 0
.L\name\()row:
    movq    \xsrc, %r13             # &X[i][0] for this row
    movq    %r12, %r15              # &Z[0][0]

    # ---------------- zero row i of X ----------------
    vxorps  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax
.L\name\()zv:
    cmpq    %r10, %rax
    jae     .L\name\()zt
    vmovups %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L\name\()zv
.L\name\()zt:
    cmpq    %r11, %rax
    jae     .L\name\()zd
    vmovsd  %xmm2, (%r13,%rax,8)    # scalar tail
    incq    %rax
    jmp     .L\name\()zt
.L\name\()zd:

    # ---------------- X[i][j] += Y[i][k] * Z[k][j] ----------------
    xorl    %ebp, %ebp              # k = 0
.L\name\()k:
    cmpq    \r_reg, %rbp
    jae     .L\name\()rd
    vbroadcastsd (%r14,%rbp,8), %ymm0

    xorl    %eax, %eax              # j = 0
.L\name\()jv:
    cmpq    %r10, %rax
    jae     .L\name\()jt
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L\name\()jv
.L\name\()jt:
    cmpq    %r11, %rax
    jae     .L\name\()kn
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .L\name\()jt
.L\name\()kn:
    incq    %rbp
    jmp     .L\name\()k

.L\name\()rd:
    leaq    (%r14,\r_reg,8), %r14   # advance Y row pointer by 8*r
    leaq    (%r13,%r11,8), %r13     # advance X row pointer by 8*q
    leaq    (%r15,%r11,8), %r15     # advance Z row pointer by 8*q
    incq    %rbx
    cmpq    \p_reg, %rbx
    jb      .L\name\()row
.endm

# ---------------------------------------------------------------------------
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # stack layout now: A@56, B@64, F@72, C@80, D@88, G@96
    # registers: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E

    # E = A * B   (p=ni, r=nk, q=nj)
    MM      a, %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    # F = C * D   (p=nj, r=nm, q=nl)
    MM      b, %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    # G = E * F   (p=ni, r=nj, q=nl)   -- only after E and F are complete
    MM      c, %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
