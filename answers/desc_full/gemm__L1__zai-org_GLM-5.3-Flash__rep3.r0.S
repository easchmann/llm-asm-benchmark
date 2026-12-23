# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 arguments:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C,   r8  = A,   r9  = B
#
# Row-major: A is ni x nk, B is nk x nj, C is ni x nj.
# For every row i:
#   C[i][j] = beta * C[i][j]                      for all j
#   for k = 0..nk-1: C[i][j] += alpha*A[i][k]*B[k][j]
#
# The vector/scalar instruction sequence mirrors the C expression tree
# exactly ((alpha*A[i][k]) * B[k][j], then added to C), k in increasing
# order, so results are bitwise identical to the scalar reference.

    .text
    .p2align 4
    .globl gemm
    .type  gemm, @function
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---- set up persistent values ------------------------------------
    movq    %rsi, %rbp            # rbp = nj (row length / B row stride)
    movq    %rdi, %r15            # r15 = ni (row count)
    movq    %rcx, %r14            # r14 = current C row pointer
    vbroadcastsd %xmm1, %ymm1     # broadcast beta into all lanes of ymm1
    xorl    %ebx, %ebx            # rbx = i = 0

    # ---- outer loop over rows of C ------------------------------------
.Lrow_loop:
    # r10 = number of column elements covered by 4-wide vector loop
    movq    %rbp, %r10
    andq    $-4, %r10

    # ---- scale whole C row by beta ------------------------------------
    xorl    %edi, %edi            # rdi = j = 0
    testq   %r10, %r10
    je      .Lscale_tail
.Lscale_vec:
    vmovupd (%r14,%rdi,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2   # beta * C[i][j..j+3]
    vmovupd %ymm2, (%r14,%rdi,8)
    addq    $4, %rdi
    cmpq    %r10, %rdi
    jb      .Lscale_vec
.Lscale_tail:
    cmpq    %rbp, %rdi
    jae     .Lscale_done
    vmulsd  (%r14,%rdi,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%r14,%rdi,8)
    incq    %rdi
    jmp     .Lscale_tail
.Lscale_done:

    # ---- k loop setup --------------------------------------------------
    xorl    %r12d, %r12d          # r12 = k = 0
    movq    %r9, %rsi             # rsi = &B[k][0] (current B row)
    movq    %rbx, %rax
    imulq   %rdx, %rax            # rax = i * nk
    leaq    (%r8,%rax,8), %r13    # r13 = &A[i][0]

    # ---- accumulate over k ---------------------------------------------
.Lk_loop:
    vmulsd  (%r13), %xmm0, %xmm2  # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2     # broadcast v = alpha*A[i][k]
    xorl    %edi, %edi            # rdi = j = 0
    testq   %r10, %r10
    je      .Lmac_tail
.Lmac_vec:
    vmulpd  (%rsi,%rdi,8), %ymm2, %ymm3   # v * B[k][j..j+3]
    vaddpd  (%r14,%rdi,8), %ymm3, %ymm3   # += C[i][j..j+3]
    vmovupd %ymm3, (%r14,%rdi,8)
    addq    $4, %rdi
    cmpq    %r10, %rdi
    jb      .Lmac_vec
.Lmac_tail:
    cmpq    %rbp, %rdi
    jae     .Lk_next
.Lmac_scalar:
    vmulsd  (%rsi,%rdi,8), %xmm2, %xmm3   # v * B[k][j]
    vaddsd  (%r14,%rdi,8), %xmm3, %xmm3   # += C[i][j]
    vmovsd  %xmm3, (%r14,%rdi,8)
    incq    %rdi
    cmpq    %rbp, %rdi
    jb      .Lmac_scalar
.Lk_next:
    addq    $8, %r13                      # next A[i][k]
    leaq    (%rsi,%rbp,8), %rsi           # next B row
    incq    %r12
    cmpq    %rdx, %r12
    jb      .Lk_loop

    # ---- advance to next row of C --------------------------------------
    leaq    (%r14,%rbp,8), %r14
    incq    %rbx
    cmpq    %r15, %rbx
    jb      .Lrow_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
