# mm3.S -- x86-64 implementation of three chained matrix multiplies:
#   E(ni x nj) = A(ni x nk) * B(nk x nj)
#   F(nj x nl) = C(nj x nm) * D(nm x nl)
#   G(ni x nl) = E(ni x nj) * F(nj x nl)
# GNU assembler, AT&T syntax, System V AMD64 calling convention.
# Uses AVX (256-bit, 4 doubles/vector) with scalar tails; no calls.

    .text

#-----------------------------------------------------------------------
# Kernel macro: OUT(M x N) = X(M x K) * Y(K x N), all row-major doubles.
#
#   \MREG  register holding M
#   \KREG  register holding K
#   \NREG  register holding N
#   \XOP   operand yielding base pointer of X
#   \YOP   operand yielding base pointer of Y
#   \OUTOP operand yielding base pointer of OUT
#
# Clobbers: rax, rcx, rdx, rsi, rdi, r8, r10, r11, ymm0, ymm1.
# Preserves: r9, r12-r15, rbx, rbp (so size regs and E pointer survive).
#-----------------------------------------------------------------------
    .macro MATMUL MREG, KREG, NREG, XOP, YOP, OUTOP
    movq    \XOP,   %rsi            # rsi = Xrow  (row i of X)
    movq    \YOP,   %rdx            # rdx = Ybase (constant)
    movq    \OUTOP, %rdi            # rdi = Orow  (row i of OUT)
    movq    \NREG,  %rcx
    andq    $-4,    %rcx            # rcx = N4 = N & ~3 (vector bound)
    xorl    %r11d,  %r11d           # r11 = i = 0

.Louter\@:
    # ---- init pass, k = 0: OUT[i][:] = X[i][0] * Y[0][:] ----
    vbroadcastsd (%rsi), %ymm0      # ymm0 = X[i][0] in all lanes
    xorl    %eax,   %eax            # rax = j = 0
.Linitvec\@:
    cmpq    %rcx,   %rax
    jae     .Linittail\@
    vmovupd (%rdx,%rax,8), %ymm1    # Y[0][j..j+3]
    vmulpd  %ymm0,  %ymm1, %ymm1
    vmovupd %ymm1,  (%rdi,%rax,8)   # store (initializes the row)
    addq    $4,     %rax
    jmp     .Linitvec\@
.Linittail\@:                       # scalar tail, j in [N4, N)
    cmpq    \NREG,  %rax
    jae     .Linitdone\@
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  %xmm0,  %xmm1, %xmm1
    vmovsd  %xmm1,  (%rdi,%rax,8)
    incq    %rax
    jmp     .Linittail\@
.Linitdone\@:

    # ---- accumulate passes, k = 1 .. K-1: OUT[i][:] += X[i][k]*Y[k][:]
    movq    $1,     %r10            # r10 = k = 1
    leaq    (%rdx,\NREG,8), %r8     # r8 = Yrow = &Y[1][0]
.Lkloop\@:
    cmpq    \KREG,  %r10
    jae     .Lkdone\@
    vbroadcastsd (%rsi,%r10,8), %ymm0   # ymm0 = X[i][k]
    xorl    %eax,   %eax            # j = 0
.Laccvec\@:
    cmpq    %rcx,   %rax
    jae     .Lacctail\@
    vmovupd (%r8,%rax,8), %ymm1     # Y[k][j..j+3]
    vmulpd  %ymm0,  %ymm1, %ymm1
    vaddpd  (%rdi,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1,  (%rdi,%rax,8)
    addq    $4,     %rax
    jmp     .Laccvec\@
.Lacctail\@:                        # scalar tail, j in [N4, N)
    cmpq    \NREG,  %rax
    jae     .Laccdone\@
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  %xmm0,  %xmm1, %xmm1
    vaddsd  (%rdi,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1,  (%rdi,%rax,8)
    incq    %rax
    jmp     .Lacctail\@
.Laccdone\@:
    incq    %r10                    # k++
    leaq    (%r8,\NREG,8), %r8      # Yrow += N*8
    jmp     .Lkloop\@
.Lkdone\@:

    leaq    (%rdi,\NREG,8), %rdi    # Orow += N*8
    leaq    (%rsi,\KREG,8), %rsi    # Xrow += K*8
    incq    %r11                    # i++
    cmpq    \MREG,  %r11
    jb      .Louter\@
    .endm

#-----------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Register args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# Stack args at entry: A=[rsp+8] B=[rsp+16] F=[rsp+24]
#                      C=[rsp+32] D=[rsp+40] G=[rsp+48]
#-----------------------------------------------------------------------
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # stack args now at fixed rbp-relative offsets:
    #   A=16(%rbp) B=24(%rbp) F=32(%rbp) C=40(%rbp) D=48(%rbp) G=56(%rbp)

    movq    %rdi, %r12              # r12 = ni
    movq    %rsi, %r13              # r13 = nj
    movq    %rdx, %r14              # r14 = nk
    movq    %rcx, %r15              # r15 = nl
    movq    %r8,  %rbx              # rbx = nm
    # r9 = E, kept untouched until M3 consumes it

    # M1: E(ni x nj) = A(ni x nk) * B(nk x nj)
    MATMUL  %r12, %r14, %r13, 16(%rbp), 24(%rbp), %r9

    # M2: F(nj x nl) = C(nj x nm) * D(nm x nl)
    MATMUL  %r13, %rbx, %r15, 40(%rbp), 48(%rbp), 32(%rbp)

    # M3: G(ni x nl) = E(ni x nj) * F(nj x nl)
    MATMUL  %r12, %r13, %r15, %r9, 32(%rbp), 56(%rbp)

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
