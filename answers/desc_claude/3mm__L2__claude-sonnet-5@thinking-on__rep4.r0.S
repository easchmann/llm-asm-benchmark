    .text
    .globl mm3
    .p2align 4

# ------------------------------------------------------------------
# MATMUL Mc, Nc, Kc, Xp, Yp, Zp
#   Computes Z = X * Y where
#     X is (M x K), Y is (K x N), Z is (M x N), all row-major doubles.
#   Mc,Nc,Kc,Xp,Yp,Zp are memory operands (stack slots holding the
#   counts / base pointers), e.g. "-8(%rbp)".
#
#   Uses only caller-saved registers: rax, rcx, rdx, r8, r9, r10.
# ------------------------------------------------------------------
    .macro MATMUL Mc, Nc, Kc, Xp, Yp, Zp
    xorq    %rax, %rax               # i = 0
.Louter\@:
    movq    \Mc, %r8
    cmpq    %r8, %rax
    jge     .Ldone_outer\@

    xorq    %rcx, %rcx               # j = 0
.Linner\@:
    movq    \Nc, %r8
    cmpq    %r8, %rcx
    jge     .Ldone_inner\@

    xorpd   %xmm0, %xmm0             # sum = 0
    xorq    %rdx, %rdx               # k = 0
.Lk\@:
    movq    \Kc, %r8
    cmpq    %r8, %rdx
    jge     .Lk_done\@

    # xmm1 = X[i*K + k]
    movq    \Kc, %r9
    imulq   %rax, %r9                # r9 = i*K
    addq    %rdx, %r9                # r9 = i*K + k
    movq    \Xp, %r10
    leaq    (%r10, %r9, 8), %r10
    movsd   (%r10), %xmm1

    # xmm2 = Y[k*N + j]
    movq    \Nc, %r9
    imulq   %rdx, %r9                # r9 = k*N
    addq    %rcx, %r9                # r9 = k*N + j
    movq    \Yp, %r10
    leaq    (%r10, %r9, 8), %r10
    movsd   (%r10), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lk\@
.Lk_done\@:

    # Z[i*N + j] = sum
    movq    \Nc, %r9
    imulq   %rax, %r9                # r9 = i*N
    addq    %rcx, %r9                # r9 = i*N + j
    movq    \Zp, %r10
    leaq    (%r10, %r9, 8), %r10
    movsd   %xmm0, (%r10)

    incq    %rcx
    jmp     .Linner\@
.Ldone_inner\@:
    incq    %rax
    jmp     .Louter\@
.Ldone_outer\@:
    .endm

# ------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Register args: ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8, E=r9
# Stack args (at entry, before push %rbp):
#   [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G
# After push %rbp; mov %rsp,%rbp:
#   A=16(%rbp) B=24(%rbp) F=32(%rbp) C=40(%rbp) D=48(%rbp) G=56(%rbp)
#
# Local stack slots (relative to %rbp):
#   -8  ni    -16 nj    -24 nk    -32 nl    -40 nm    -48 E
#   -56 A     -64 B     -72 F     -80 C     -88 D     -96 G
# ------------------------------------------------------------------
mm3:
    push    %rbp
    mov     %rsp, %rbp
    sub     $96, %rsp

    movq    %rdi, -8(%rbp)           # ni
    movq    %rsi, -16(%rbp)          # nj
    movq    %rdx, -24(%rbp)          # nk
    movq    %rcx, -32(%rbp)          # nl
    movq    %r8,  -40(%rbp)          # nm
    movq    %r9,  -48(%rbp)          # E

    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)          # A
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)          # B
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)          # F
    movq    40(%rbp), %rax
    movq    %rax, -80(%rbp)          # C
    movq    48(%rbp), %rax
    movq    %rax, -88(%rbp)          # D
    movq    56(%rbp), %rax
    movq    %rax, -96(%rbp)          # G

    # E (ni x nj) = A (ni x nk) * B (nk x nj)
    MATMUL  -8(%rbp), -16(%rbp), -24(%rbp), -56(%rbp), -64(%rbp), -48(%rbp)

    # F (nj x nl) = C (nj x nm) * D (nm x nl)
    MATMUL  -16(%rbp), -32(%rbp), -40(%rbp), -80(%rbp), -88(%rbp), -72(%rbp)

    # G (ni x nl) = E (ni x nj) * F (nj x nl)
    MATMUL  -8(%rbp), -32(%rbp), -16(%rbp), -48(%rbp), -72(%rbp), -96(%rbp)

    leave
    ret
