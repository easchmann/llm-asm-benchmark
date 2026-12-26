# mm3.S - triple matrix multiply over row-major double matrices:
#   E(ni x nj) = A(ni x nk) * B(nk x nj)
#   F(nj x nl) = C(nj x nm) * D(nm x nl)
#   G(ni x nl) = E(ni x nj) * F(nj x nl)
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64 argument locations:
#   ni=rdi  nj=rsi  nk=rdx  nl=rcx  nm=r8  E=r9
#   on stack at entry: A=8(%rsp) B=16(%rsp) F=24(%rsp) C=32(%rsp)
#                      D=40(%rsp) G=48(%rsp)

    .text
    .globl  mm3
    .type   mm3, @function

#-----------------------------------------------------------------------
# GEMM kernel: Z(R x N) = X(R x K) * Y(K x N), row-major, elem size 8.
# Loop order i -> k -> j, vectorized along j (4/2/1 columns per step,
# AVX 256-bit with 128-bit and scalar tails).  ymm3 must hold zero.
#   \R   row count register (>= 1)
#   \K   inner dim: register or memory operand (>= 1)
#   \N   column count register, \NB its low byte name
#   \X,\Y,\Z  pointers: registers or memory operands (Z register)
# Clobbers: rax rcx rdx rsi rdi r8 r9 r10 r11, ymm0-ymm2.
#-----------------------------------------------------------------------
    .macro  MM3_GEMM R, K, N, NB, X, Y, Z
    movq    \N, %rdi
    shlq    $3, %rdi              # rdi = S  = 8*N (Z/Y row stride)
    movq    \N, %r11
    shlq    $3, %r11
    andq    $-32, %r11            # r11 = LB = 8*(N & -4) (vector bound)
    movq    \Z, %r8               # r8  = current Z row pointer
    movq    \X, %r9               # r9  = current X row pointer
    movq    \R, %r10              # r10 = i countdown

.Lmm3_i\@:
    # ---- zero the current Z row (accumulation starts from 0) ----
    xorl    %ecx, %ecx
.Lmm3_zv\@:
    cmpq    %r11, %rcx
    jae     .Lmm3_zt\@
    vmovupd %ymm3, (%r8,%rcx)
    addq    $32, %rcx
    jmp     .Lmm3_zv\@
.Lmm3_zt\@:
    testb   $2, \NB
    je      1f
    vmovupd %xmm3, (%r8,%rcx)
    addq    $16, %rcx
1:
    testb   $1, \NB
    je      2f
    vmovsd  %xmm3, (%r8,%rcx)
2:
    # ---- k loop: Z[i][:] += X[i][k] * Y[k][:] ----
    movq    %r9, %rax             # rax = &X[i][0]
    movq    \K, %rdx              # rdx = k countdown
    leaq    (%r9,%rdx,8), %r9     # advance X row by 8*K for next i
    movq    \Y, %rsi              # rsi = current Y row pointer
.Lmm3_k\@:
    vbroadcastsd (%rax), %ymm1    # X[i][k] broadcast to all 4 lanes
    addq    $8, %rax
    xorl    %ecx, %ecx            # rcx = byte offset along the row
.Lmm3_jv\@:
    cmpq    %r11, %rcx
    jae     .Lmm3_jt\@
    vmovupd (%r8,%rcx), %ymm0     # Z[i][j..j+3]
    vmovupd (%rsi,%rcx), %ymm2    # Y[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rcx)
    addq    $32, %rcx
    jmp     .Lmm3_jv\@
.Lmm3_jt\@:                       # 2-column tail (xmm halves; lanes equal)
    testb   $2, \NB
    je      3f
    vmovupd (%r8,%rcx), %xmm0
    vmovupd (%rsi,%rcx), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vmovupd %xmm0, (%r8,%rcx)
    addq    $16, %rcx
3:                                # 1-column tail (scalar)
    testb   $1, \NB
    je      4f
    vmovsd  (%r8,%rcx), %xmm0
    vmovsd  (%rsi,%rcx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rcx)
4:
    addq    %rdi, %rsi            # next Y row
    decq    %rdx
    jnz     .Lmm3_k\@
    addq    %rdi, %r8             # next Z row
    decq    %r10
    jnz     .Lmm3_i\@
    .endm
#-----------------------------------------------------------------------

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # stack args now at: A=56 B=64 F=72 C=80 D=88 G=96 (%rsp)
    movq    %rdi, %r12            # r12 = ni
    movq    %rsi, %rbx            # rbx = nj
    movq    %rcx, %r13            # r13 = nl
    movq    %r9,  %r14            # r14 = E
    movq    72(%rsp), %r15        # r15 = F
    movq    96(%rsp), %rbp        # rbp = G
    movq    56(%rsp), %rax        # A
    movq    64(%rsp), %rcx        # B
    movq    80(%rsp), %rsi        # C
    movq    88(%rsp), %rdi        # D
    subq    $56, %rsp             # local frame; rsp 16-byte aligned
    movq    %rdx,  0(%rsp)        # nk
    movq    %r8,   8(%rsp)        # nm
    movq    %rax, 16(%rsp)        # A
    movq    %rcx, 24(%rsp)        # B
    movq    %rsi, 32(%rsp)        # C
    movq    %rdi, 40(%rsp)        # D
    vxorpd  %ymm3, %ymm3, %ymm3   # permanent zero register

    # E(ni x nj) = A(ni x nk) * B(nk x nj)
    MM3_GEMM %r12, 0(%rsp), %rbx, %bl,   16(%rsp), 24(%rsp), %r14
    # F(nj x nl) = C(nj x nm) * D(nm x nl)
    MM3_GEMM %rbx, 8(%rsp), %r13, %r13b, 32(%rsp), 40(%rsp), %r15
    # G(ni x nl) = E(ni x nj) * F(nj x nl)
    MM3_GEMM %r12, %rbx,    %r13, %r13b, %r14,     %r15,     %rbp

    vzeroupper
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
