# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64: ni=rdi, nj=rsi, nk=rdx, alpha=xmm0, beta=xmm1, C=rcx, A=r8, B=r9
# Row-major layout; byte strides: 8*nj (rows of C and B), 8*nk (rows of A).
#
# Per row i: scale C row by beta, then for k = 0..nk-1 compute
# s = alpha * A[i][k], broadcast s, and do C_row[j] += s * B[k][j]
# over the whole row (axpy-style, contiguous access, 4 doubles per vector).
# Only plain AVX (256-bit, unaligned) plus scalar double ops are used; no FMA.
#
# Bug fixed vs. previous version: the B row pointer r8 walked forward by
# 8*nj bytes while sweeping the j loop, and the code *additionally* added
# rbp (= 8*nj) after each k, advancing B by two rows per k iteration
# (and skipping rows for k >= 1). Since the sweep already leaves r8 at
# B + (k+1)*8*nj when the k body ends, the extra increment is removed.

    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rsi, %rbx              # rbx = nj
    mov  %rdx, %r12              # r12 = nk
    lea  (,%rbx,8), %rbp         # rbp = 8*nj = row stride of C and B
    vbroadcastsd %xmm0, %ymm0    # ymm0 = alpha broadcast (low lane keeps alpha)
    vbroadcastsd %xmm1, %ymm1    # ymm1 = beta broadcast  (low lane keeps beta)
    mov  %r9,  %r15              # r15 = B base
    mov  %rcx, %r13              # r13 = current C row pointer
    mov  %r8,  %r14              # r14 = current A row pointer
                                 # rdi = i loop counter (ni, counts down)

.Lrow:
    # ---------------- pass 1: C row i *= beta ----------------
    mov  %r13, %r10              # r10 = running pointer into C row
    mov  %rbx, %rcx              # rcx = remaining elements (nj)
.Lbeta_vec:
    cmp  $4, %rcx
    jl   .Lbeta_tail
    vmulpd (%r10), %ymm1, %ymm3  # 4 doubles: beta * C[j..j+3]
    vmovupd %ymm3, (%r10)        # unaligned store, no alignment assumption
    add  $32, %r10
    sub  $4, %rcx
    jmp  .Lbeta_vec
.Lbeta_tail:
    test %rcx, %rcx
    jz   .Lbeta_done
    vmulsd (%r10), %xmm1, %xmm3  # scalar fixup (0..3 elements)
    vmovsd %xmm3, (%r10)
    add  $8, %r10
    dec  %rcx
    jmp  .Lbeta_tail
.Lbeta_done:

    # ---------------- pass 2: accumulate over k ----------------
    xor  %r9, %r9                # k = 0 (ascending, matches reference sum order)
    mov  %r15, %r8               # r8 = B row pointer for current k
.Lkloop:
    vmulsd (%r14,%r9,8), %xmm0, %xmm2   # s = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2
    mov  %r13, %r10              # r10 = running pointer into C row
    mov  %rbx, %rcx
.Lacc_vec:
    cmp  $4, %rcx
    jl   .Lacc_tail
    vmulpd (%r8), %ymm2, %ymm3   # s * B[k][j..j+3]
    vaddpd (%r10), %ymm3, %ymm3  # + C[j..j+3]
    vmovupd %ymm3, (%r10)
    add  $32, %r10
    add  $32, %r8                # advance B sweep pointer with C pointer
    sub  $4, %rcx
    jmp  .Lacc_vec
.Lacc_tail:
    test %rcx, %rcx
    jz   .Lacc_done
    vmulsd (%r8), %xmm2, %xmm3   # scalar fixup (0..3 elements)
    vaddsd (%r10), %xmm3, %xmm3
    vmovsd %xmm3, (%r10)
    add  $8, %r10
    add  $8, %r8
    dec  %rcx
    jmp  .Lacc_tail
.Lacc_done:
    # NOTE: no extra advance of r8 here. The j sweep has already walked
    # r8 through exactly 8*nj bytes, so at the end of the k body
    # r8 = B + (k+1)*8*nj, i.e. the base of B row k+1.
    inc  %r9
    cmp  %r12, %r9
    jl   .Lkloop

    # ---------------- end of row i ----------------
    add  %rbp, %r13              # next row of C
    lea  (%r14,%r12,8), %r14     # next row of A (advance by 8*nk)
    dec  %rdi
    jnz  .Lrow

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size gemm, .-gemm
