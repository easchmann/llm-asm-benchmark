    .text
    .globl  mm3
    .type   mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# On entry:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   stack (from 8(%rsp) up): A, B, F, C, D, G
#
# Stack frame layout after prologue (6 pushes + sub $96):
#    0(%rsp) = ni     8(%rsp) = nj    16(%rsp) = nk
#   24(%rsp) = nl    32(%rsp) = nm    40(%rsp) = E
#   48(%rsp) = A     56(%rsp) = B     64(%rsp) = F
#   72(%rsp) = C     80(%rsp) = D     88(%rsp) = G

# ---------------------------------------------------------------
# MATMUL P, Q, R, X, U, V
#   Computes X(p x q) = U(p x r) * V(r x q), all row-major.
#   P,Q,R,X,U,V are stack-frame byte offsets of the parameters.
#   Loop order:  i, k, j   with j vectorized (4 doubles / ymm).
#   Clobbers: rax, rbx, rcx, rbp, r8, r10-r15 (all reloaded per call
#   from the frame) and ymm0-ymm2.
# ---------------------------------------------------------------
.macro MATMUL P, Q, R, X, U, V
    movq    \Q(%rsp), %r10          # r10 = q
    movq    %r10, %r13
    shlq    $3, %r13                # r13 = q*8 (row stride of X and of V)
    movq    %r10, %r8
    andq    $-4, %r8                # r8  = q & ~3  (multiple-of-4 part)
    movq    \V(%rsp), %r11          # r11 = V base
    movq    \P(%rsp), %r12          # r12 = rows remaining
    movq    \X(%rsp), %r14          # r14 = current X row
    movq    \U(%rsp), %r15          # r15 = running cursor through U
1:
    testq   %r12, %r12
    jz      8f
    # zero current row of X
    movq    %r14, %rdi
    movq    %r10, %rcx
    xorl    %eax, %eax
    rep stosq
    # accumulate sum_k U(i,k)*V(k,:)
    movq    \R(%rsp), %rbx          # rbx = k remaining
    movq    %r11, %rbp              # rbp = current V row
2:
    testq   %rbx, %rbx
    jz      7f
    vbroadcastsd (%r15), %ymm1      # u = U(i,k) in all lanes
    xorl    %ecx, %ecx              # j = 0
3:                                  # vector part: 4 columns at a time
    cmpq    %r8, %rcx
    jae     4f
    vmovupd (%r14,%rcx,8), %ymm0
    vmulpd  (%rbp,%rcx,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     3b
4:                                  # scalar tail: q & 3 leftover columns
    cmpq    %r10, %rcx
    jae     6f
    vmovsd  (%rbp,%rcx,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%r14,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rcx,8)
    addq    $1, %rcx
    jmp     4b
6:
    addq    $8, %r15                # next U element
    addq    %r13, %rbp              # next V row
    decq    %rbx
    jmp     2b
7:
    addq    %r13, %r14              # next X row
    decq    %r12
    jmp     1b
8:
.endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp

    # save all arguments in the stack frame
    movq    %rdi, 0(%rsp)           # ni
    movq    %rsi, 8(%rsp)           # nj
    movq    %rdx, 16(%rsp)          # nk
    movq    %rcx, 24(%rsp)          # nl
    movq    %r8, 32(%rsp)           # nm
    movq    %r9, 40(%rsp)           # E
    movq    152(%rsp), %rax         # A (R+8,  R = entry %rsp)
    movq    %rax, 48(%rsp)
    movq    160(%rsp), %rax         # B
    movq    %rax, 56(%rsp)
    movq    168(%rsp), %rax         # F
    movq    %rax, 64(%rsp)
    movq    176(%rsp), %rax         # C
    movq    %rax, 72(%rsp)
    movq    184(%rsp), %rax         # D
    movq    %rax, 80(%rsp)
    movq    192(%rsp), %rax         # G
    movq    %rax, 88(%rsp)

    # E(ni x nj) = A(ni x nk) * B(nk x nj)
    MATMUL  0, 8, 16, 40, 48, 56

    # F(nj x nl) = C(nj x nm) * D(nm x nl)
    MATMUL  8, 24, 32, 64, 72, 80

    # G(ni x nl) = E(ni x nj) * F(nj x nl)
    MATMUL  0, 24, 8, 88, 40, 64

    vzeroupper
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
