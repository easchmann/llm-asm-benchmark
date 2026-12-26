################################################################################
# mm3:  G = (A*B)(C*D)
#
#   void mm3(long ni, long nj, long nk, long nl, long nm,
#            double *E, const double *A, const double *B,
#            double *F, const double *C, const double *D, double *G)
#
# Computed as three plain row-major matrix multiplications:
#   Phase 1: E = A * B     (M=ni, K=nk, N=nj)
#   Phase 2: F = C * D     (M=nj, K=nm, N=nl)
#   Phase 3: G = E * F     (M=ni, K=nj, N=nl)
#
# Each phase is the same triple loop expanded inline via the MATMUL macro
# (no calls of any kind).  Columns are processed in 16-column AVX blocks
# (four ymm accumulators), then 4-column AVX blocks, then a VEX scalar tail,
# so any N >= 1 is handled exactly, with no out-of-bounds accesses.
#
# System V argument locations at entry (declaration order ni,nj,nk,nl,nm,
# E,A,B,F,C,D,G; the first six go to registers, the rest to the stack
# IN THAT ORDER -- note F comes before C and D on the stack):
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   [rsp+8]=A  [rsp+16]=B  [rsp+24]=F  [rsp+32]=C  [rsp+40]=D  [rsp+48]=G
#
# After the 7 pushes below (56 bytes), the fixed stack map is:
#   [rsp]=E  [rsp+8]=r15 [rsp+16]=r14 [rsp+24]=r13 [rsp+32]=r12
#   [rsp+40]=rbp [rsp+48]=rbx [rsp+56]=ret addr
#   [rsp+64]=A [rsp+72]=B [rsp+80]=F [rsp+88]=C [rsp+96]=D [rsp+104]=G
#
# Persistent registers for the whole function:
#   rbx=ni  rbp=nj  r12=nk  r13=nl  r14=nm  r15=8*N (row stride of W and Y)
#
# Working registers inside one phase:
#   rdi = current X row pointer (advances by 8*K per row)
#   rsi = current Y row pointer (advances by 8*N per row)
#   r10 = W base pointer
#   rcx = j (column)          rax = k (inner loop)
#   rdx = walking pointer down the columns of W (advances by 8*N per k)
#   r8  = i (row)             r9 = scratch bound (j+16 / j+4)
#   ymm0-ymm3 = accumulators (16-col block), ymm4 = broadcast X[i][k],
#   ymm5 = product temp, xmm0/xmm1 = scalar tail accumulator/temp.
# All vector instructions are VEX-encoded AVX/AVX2 (no AVX-512, no FMA).
################################################################################

    .text

# ---------------------------------------------------------------------------
# MATMUL  Xoff, Woff, Yoff, Mr, Kr, Nr
#   Y = X * W,  X is MxK, W is KxN, Y is MxN, all row-major.
#   Xoff/Woff/Yoff: stack offsets of the matrix base pointers.
#   Mr/Kr/Nr: registers holding M, K, N.
# ---------------------------------------------------------------------------
    .macro MATMUL Xoff, Woff, Yoff, Mr, Kr, Nr
    movq    \Xoff(%rsp), %rdi       # rdi = &X[0][0] (becomes row pointer)
    movq    \Yoff(%rsp), %rsi       # rsi = &Y[0][0] (becomes row pointer)
    movq    \Woff(%rsp), %r10       # r10 = W base
    leaq    (, \Nr, 8), %r15        # r15 = 8*N: row stride of W and of Y
    xorq    %r8, %r8                # i = 0
.Lmm_row\@:
    cmpq    \Mr, %r8
    jae     .Lmm_done\@             # i == M -> phase finished
    xorq    %rcx, %rcx              # j = 0

    # ---- 16-column blocks: while (j+16 <= N) ----
    leaq    16(%rcx), %r9
    cmpq    \Nr, %r9
    ja      .Lmm_try4\@
.Lmm_blk16\@:
    vxorpd  %ymm0, %ymm0, %ymm0     # 4 accumulators, columns j..j+15
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    leaq    (%r10, %rcx, 8), %rdx   # rdx = &W[0][j]
    xorq    %rax, %rax              # k = 0  (K >= 1, so a do-while is safe)
.Lmm_k16\@:
    vbroadcastsd (%rdi, %rax, 8), %ymm4   # ymm4 = X[i][k]
    vmulpd  (%rdx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0     # += X[i][k] * W[k][j+0..3]
    vmulpd  32(%rdx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1     # += X[i][k] * W[k][j+4..7]
    vmulpd  64(%rdx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # += X[i][k] * W[k][j+8..11]
    vmulpd  96(%rdx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3     # += X[i][k] * W[k][j+12..15]
    addq    %r15, %rdx              # next row of W (+8*N bytes)
    incq    %rax
    cmpq    \Kr, %rax
    jb      .Lmm_k16\@
    vmovupd %ymm0, (%rsi, %rcx, 8)      # Y[i][j+0..3]
    vmovupd %ymm1, 32(%rsi, %rcx, 8)    # Y[i][j+4..7]
    vmovupd %ymm2, 64(%rsi, %rcx, 8)    # Y[i][j+8..11]
    vmovupd %ymm3, 96(%rsi, %rcx, 8)    # Y[i][j+12..15]
    addq    $16, %rcx
    leaq    16(%rcx), %r9
    cmpq    \Nr, %r9
    jbe     .Lmm_blk16\@

    # ---- 4-column blocks: while (j+4 <= N) ----
.Lmm_try4\@:
    leaq    4(%rcx), %r9
    cmpq    \Nr, %r9
    ja      .Lmm_try1\@
.Lmm_blk4\@:
    vxorpd  %ymm0, %ymm0, %ymm0
    leaq    (%r10, %rcx, 8), %rdx   # rdx = &W[0][j]
    xorq    %rax, %rax
.Lmm_k4\@:
    vbroadcastsd (%rdi, %rax, 8), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0     # += X[i][k] * W[k][j..j+3]
    addq    %r15, %rdx
    incq    %rax
    cmpq    \Kr, %rax
    jb      .Lmm_k4\@
    vmovupd %ymm0, (%rsi, %rcx, 8)  # Y[i][j..j+3]
    addq    $4, %rcx
    leaq    4(%rcx), %r9
    cmpq    \Nr, %r9
    jbe     .Lmm_blk4\@

    # ---- scalar tail: while (j < N) ----
.Lmm_try1\@:
    cmpq    \Nr, %rcx
    jae     .Lmm_next_row\@
.Lmm_blk1\@:
    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    (%r10, %rcx, 8), %rdx   # rdx = &W[0][j]
    xorq    %rax, %rax
.Lmm_k1\@:
    vmovsd  (%rdi, %rax, 8), %xmm1  # X[i][k]
    vmulsd  (%rdx), %xmm1, %xmm1    # * W[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r15, %rdx
    incq    %rax
    cmpq    \Kr, %rax
    jb      .Lmm_k1\@
    vmovsd  %xmm0, (%rsi, %rcx, 8)  # Y[i][j]
    incq    %rcx
    cmpq    \Nr, %rcx
    jb      .Lmm_blk1\@

.Lmm_next_row\@:
    leaq    (%rdi, \Kr, 8), %rdi    # X row pointer += 8*K
    addq    %r15, %rsi              # Y row pointer += 8*N
    incq    %r8
    jmp     .Lmm_row\@
.Lmm_done\@:
    .endm

# ---------------------------------------------------------------------------
# function entry
# ---------------------------------------------------------------------------
    .p2align 4
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r9                 # park E pointer at [rsp]

    movq    %rdi, %rbx          # rbx = ni
    movq    %rsi, %rbp          # rbp = nj
    movq    %rdx, %r12          # r12 = nk
    movq    %rcx, %r13          # r13 = nl
    movq    %r8,  %r14          # r14 = nm

    # Phase 1: E = A * B    X=A [rsp+64], W=B [rsp+72], Y=E [rsp]
    #          M=ni=rbx, K=nk=r12, N=nj=rbp
    MATMUL  64, 72, 0, %rbx, %r12, %rbp

    # Phase 2: F = C * D    X=C [rsp+88], W=D [rsp+96], Y=F [rsp+80]
    #          M=nj=rbp, K=nm=r14, N=nl=r13
    #          (stack order is A,B,F,C,D,G -- F is at 80, C at 88, D at 96)
    MATMUL  88, 96, 80, %rbp, %r14, %r13

    # Phase 3: G = E * F    X=E [rsp], W=F [rsp+80], Y=G [rsp+104]
    #          M=ni=rbx, K=nj=rbp, N=nl=r13
    MATMUL  0, 80, 104, %rbx, %rbp, %r13

    vzeroupper
    popq    %r9                 # discard saved E pointer
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
