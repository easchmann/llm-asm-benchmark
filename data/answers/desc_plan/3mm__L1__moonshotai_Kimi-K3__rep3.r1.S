# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   stack (after rbp frame): 16(%rbp)=A  24(%rbp)=B  32(%rbp)=F
#                            40(%rbp)=C  48(%rbp)=D  56(%rbp)=G
#   (note: F is argument #9, it comes BEFORE C and D on the stack)
#
# Computes E=A*B, F=C*D, G=E*F (row-major doubles), strictly in order.
# AVX (256-bit) kernel: 8 columns per block with two 4-wide accumulators,
# one 4-column tail block, then up to 3 scalar columns. No calls.

    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------------
# MMPHASE R, K, N, LHS, RHS, OUT   (all operands are memory refs off %rbp)
#
# Steady-state register use inside the loops:
#   r10 = R (row count)        r14 = i
#   r9  = Kb = K*8             r15 = k count (counted down)
#   r8  = Nb = N*8             r12 = rhs row cursor
#   rbx = lhs row ptr          rdx = lhs element cursor
#   rcx = rhs base             rax = column byte offset
#   r13 = out row ptr
#   rdi = limit8 = Nb & -64    rsi = limit4 = Nb & -32
#   ymm0/ymm1 accumulators, ymm2 broadcast lhs elt, ymm3/ymm4 rhs loads
# ---------------------------------------------------------------------------
    .macro MMPHASE Rop, Kop, Nop, LHSop, RHSop, OUTop
    movq    \Rop, %r10
    movq    \Kop, %rdx
    leaq    0(,%rdx,8), %r9         # Kb = K*8
    movq    \Nop, %rdx
    leaq    0(,%rdx,8), %r8         # Nb = N*8
    movq    \LHSop, %rbx            # lhs row pointer
    movq    \RHSop, %rcx            # rhs base
    movq    \OUTop, %r13            # out row pointer
    movq    %r8, %rdi
    andq    $-64, %rdi              # limit8 bytes (multiple of 8 columns)
    movq    %r8, %rsi
    andq    $-32, %rsi              # limit4 bytes (multiple of 4 columns)
    xorl    %r14d, %r14d            # i = 0
0:  cmpq    %r10, %r14              # while (i < R)
    jae     9f

    # ---------- 8-column main blocks ----------
    xorl    %eax, %eax              # j byte offset = 0
1:  cmpq    %rdi, %rax
    jae     2f
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    %rbx, %rdx              # lhs cursor
    movq    %rcx, %r12              # rhs row cursor
    movq    %r9, %r15
    shrq    $3, %r15                # k count = K
3:  vbroadcastsd (%rdx), %ymm2      # lhs[i][k]
    vmovupd (%r12,%rax), %ymm3      # rhs[k][j..j+3]
    vmovupd 32(%r12,%rax), %ymm4    # rhs[k][j+4..j+7]
    vmulpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $8, %rdx
    addq    %r8, %r12               # next rhs row
    decq    %r15
    jnz     3b
    vmovupd %ymm0, (%r13,%rax)
    vmovupd %ymm1, 32(%r13,%rax)
    addq    $64, %rax
    jmp     1b
2:
    # ---------- 4-column tail (at most once, if N & 4) ----------
    cmpq    %rdi, %rsi
    je      4f
    movq    %rdi, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rdx
    movq    %rcx, %r12
    movq    %r9, %r15
    shrq    $3, %r15
5:  vbroadcastsd (%rdx), %ymm2
    vmovupd (%r12,%rax), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $8, %rdx
    addq    %r8, %r12
    decq    %r15
    jnz     5b
    vmovupd %ymm0, (%r13,%rax)
4:
    # ---------- scalar tail columns (N mod 4 of them) ----------
    movq    %rsi, %rax
6:  cmpq    %r8, %rax
    jae     7f
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rbx, %rdx
    movq    %rcx, %r12
    movq    %r9, %r15
    shrq    $3, %r15
8:  vmovsd  (%rdx), %xmm1           # lhs[i][k]
    vmulsd  (%r12,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdx
    addq    %r8, %r12
    decq    %r15
    jnz     8b
    vmovsd  %xmm0, (%r13,%rax)
    addq    $8, %rax
    jmp     6b
7:
    incq    %r14
    addq    %r9, %rbx               # next lhs row
    addq    %r8, %r13               # next out row
    jmp     0b
9:
    .endm

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    # spill dims + E (arg regs get clobbered by loop code)
    movq    %rdi, -48(%rbp)         # ni
    movq    %rsi, -56(%rbp)         # nj
    movq    %rdx, -64(%rbp)         # nk
    movq    %rcx, -72(%rbp)         # nl
    movq    %r8,  -80(%rbp)         # nm
    movq    %r9,  -88(%rbp)         # E
    # stack args (per the actual parameter order):
    #   16(%rbp)=A   24(%rbp)=B   32(%rbp)=F
    #   40(%rbp)=C   48(%rbp)=D   56(%rbp)=G

    # Phase 1: E = A*B   (R=ni, K=nk, N=nj; lhs=A, rhs=B, out=E)
    MMPHASE -48(%rbp), -64(%rbp), -56(%rbp), 16(%rbp), 24(%rbp), -88(%rbp)
    # Phase 2: F = C*D   (R=nj, K=nm, N=nl; lhs=C, rhs=D, out=F)
    MMPHASE -56(%rbp), -80(%rbp), -72(%rbp), 40(%rbp), 48(%rbp), 32(%rbp)
    # Phase 3: G = E*F   (R=ni, K=nj, N=nl; lhs=E, rhs=F, out=G)
    MMPHASE -48(%rbp), -56(%rbp), -72(%rbp), -88(%rbp), 32(%rbp), 56(%rbp)

    vzeroupper
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
