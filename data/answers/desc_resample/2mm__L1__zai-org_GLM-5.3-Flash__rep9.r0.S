# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Computes:
#   tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]         (tmp: ni x nj)
#   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k]*C[k][j]   (D: ni x nl, in/out)
#
# GNU assembler, AT&T syntax, System V AMD64 calling convention.
# Uses only SSE2 scalar double instructions.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Integer arguments:
    #   rdi = ni        -> rbx
    #   rsi = nj        -> r12
    #   rdx = nk        -> r15
    #   rcx = nl        -> r13
    #   xmm0 = alpha
    #   xmm1 = beta
    # Stack arguments (after 5 pushes, original rsp+8 == current rsp+48):
    #   48(%rsp) = tmp, 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = C, 80(%rsp) = D
    movq    %rdi, %rbx              # rbx = ni
    movq    %rsi, %r12              # r12 = nj
    movq    %rdx, %r15              # r15 = nk
    movq    %rcx, %r13              # r13 = nl
    movq    %r8,  %r14              # r14 = tmp (base)

    leaq    (,%r12,8), %r10         # r10 = nj*8  (row stride of tmp, column stride of B)
    leaq    (,%r13,8), %r11         # r11 = nl*8  (row stride of D, column stride of C)

# ------------------------------------------------------------------
# Pass 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# ------------------------------------------------------------------
    xorl    %edi, %edi              # i = 0
    movq    56(%rsp), %rsi          # rsi = A_row = A
    movq    %r14, %rdx              # rdx = tmp_row = tmp
    movq    64(%rsp), %r8           # r8  = B (base)
.Louter1:
    xorl    %ecx, %ecx              # j = 0
.Lmid1:
    leaq    (%r8,%rcx,8), %r9       # r9 = &B[0][j]
    xorps   %xmm2, %xmm2            # acc = 0.0
    xorl    %eax, %eax              # k = 0
.Lk1:
    movsd   (%rsi,%rax,8), %xmm3    # xmm3 = A[i][k]
    mulsd   (%r9), %xmm3            # xmm3 *= B[k][j]
    addsd   %xmm3, %xmm2            # acc += xmm3
    addq    %r10, %r9               # advance to B[k+1][j]
    leaq    1(%rax), %rax
    cmpq    %r15, %rax
    jl      .Lk1
    mulsd   %xmm0, %xmm2            # acc *= alpha
    movsd   %xmm2, (%rdx)           # tmp[i][j] = acc
    addq    $8, %rdx                # tmp_row++
    incl    %ecx
    cmpq    %r12, %rcx
    jl      .Lmid1
    leaq    (%rsi,%r15,8), %rsi     # A_row += nk  (rdx already advanced nj*8)
    incl    %edi
    cmpq    %rbx, %rdi
    jl      .Louter1

# ------------------------------------------------------------------
# Pass 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
# ------------------------------------------------------------------
    xorl    %edi, %edi              # i = 0
    movq    %r14, %rsi              # rsi = tmp_row = tmp
    movq    80(%rsp), %rdx          # rdx = D_row = D
    movq    72(%rsp), %r8           # r8  = C (base)
.Louter2:
    xorl    %ecx, %ecx              # j = 0
.Lmid2:
    leaq    (%r8,%rcx,8), %r9       # r9 = &C[0][j]
    xorps   %xmm2, %xmm2            # acc = 0.0
    xorl    %eax, %eax              # k = 0
.Lk2:
    movsd   (%rsi,%rax,8), %xmm3    # xmm3 = tmp[i][k]
    mulsd   (%r9), %xmm3            # xmm3 *= C[k][j]
    addsd   %xmm3, %xmm2            # acc += xmm3
    addq    %r11, %r9               # advance to C[k+1][j]
    leaq    1(%rax), %rax
    cmpq    %r15, %rax
    jl      .Lk2
    movsd   (%rdx), %xmm3           # xmm3 = D[i][j]
    mulsd   %xmm1, %xmm3            # xmm3 *= beta
    addsd   %xmm2, %xmm3            # xmm3 += acc
    movsd   %xmm3, (%rdx)           # D[i][j] = xmm3
    addq    $8, %rdx                # D_row++
    incl    %ecx
    cmpq    %r13, %rcx
    jl      .Lmid2
    leaq    (%rsi,%r12,8), %rsi     # tmp_row += nj
    incl    %edi
    cmpq    %rbx, %rdi
    jl      .Louter2

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mm2, .-mm2
