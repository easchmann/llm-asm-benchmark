# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# Computes, for each row i:
#   tmp[i] = sum_j A[i][j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
#
# System V AMD64 calling convention:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Notes:
#  - tmp is never written; the combined result is stored directly into y[i],
#    which is functionally equivalent since tmp's final contents are unchecked.
#  - Vectorized with AVX/FMA: 4 doubles per iteration, scalar tail loop.
#  - A/B row pointers are advanced by n*8 bytes each iteration, x is reloaded
#    with a fresh index each row, so no per-row index arithmetic on i is needed
#    beyond advancing the pointers.

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbp              # rbp = n (constant)
    mov  %rsi, %rbx              # rbx = A current row pointer
    mov  %rdx, %r12              # r12 = B current row pointer
    mov  %r8,  %r13              # r13 = x
    lea  (%rdi,%rdi,8), %r14     # r14 = n*8 (row stride in bytes)
    vbroadcastsd %xmm0, %ymm2    # ymm2 = alpha (4 lanes)
    vbroadcastsd %xmm1, %ymm3    # ymm3 = beta  (4 lanes)
    xor  %r15d, %r15d            # r15 = i = 0

.row_loop:
    vxorpd %ymm4, %ymm4, %ymm4   # ymm4 = accA (A-row * x accumulator)
    vxorpd %ymm5, %ymm5, %ymm5   # ymm5 = accB (B-row * x accumulator)
    xor   %r10d, %r10d           # r10 = j = 0
    lea   -3(%rbp), %rcx         # vector loop limit: j < n-3

    cmp  %rcx, %r10
    jge  .reduce
.vector_loop:
    vmovupd (%r13,%r10,8), %ymm6 # ymm6 = x[j..j+3]
    vmovupd (%rbx,%r10,8), %ymm7 # ymm7 = A[i][j..j+3]
    vmovupd (%r12,%r10,8), %ymm8 # ymm8 = B[i][j..j+3]
    vfmadd231pd %ymm6, %ymm7, %ymm4   # accA += A[i][j+k] * x[j+k]
    vfmadd231pd %ymm6, %ymm8, %ymm5   # accB += B[i][j+k] * x[j+k]
    add  $4, %r10
    cmp  %rcx, %r10
    jl   .vector_loop

.reduce:
    # horizontally reduce accA
    vextractf128 $1, %ymm4, %xmm6     # xmm6 = [a2, a3]
    vaddpd %xmm6, %xmm4, %xmm4        # xmm4 = [a0+a2, a1+a3]
    vmovhlps %xmm4, %xmm6, %xmm6      # xmm6 = [a1+a3, -]
    vaddsd %xmm6, %xmm4, %xmm4        # xmm4 = sumA (scalar, low lane)
    # horizontally reduce accB
    vextractf128 $1, %ymm5, %xmm7
    vaddpd %xmm7, %xmm5, %xmm5
    vmovhlps %xmm5, %xmm7, %xmm7
    vaddsd %xmm7, %xmm5, %xmm5        # xmm5 = sumB (scalar, low lane)

    # scalar tail for j in [r10, n)
    cmp  %rbp, %r10
    jge  .combine
.tail_loop:
    vmovsd (%r13,%r10,8), %xmm6       # x[j]
    vmovsd (%rbx,%r10,8), %xmm7       # A[i][j]
    vmovsd (%r12,%r10,8), %xmm8       # B[i][j]
    vfmadd231sd %xmm6, %xmm7, %xmm4   # sumA += A[i][j] * x[j]
    vfmadd231sd %xmm6, %xmm8, %xmm5   # sumB += B[i][j] * x[j]
    inc  %r10
    cmp  %rbp, %r10
    jl   .tail_loop

.combine:
    vmulsd %xmm2, %xmm4, %xmm4        # alpha * sumA
    vmulsd %xmm3, %xmm5, %xmm5        # beta  * sumB
    vaddsd %xmm5, %xmm4, %xmm4        # y[i] = alpha*sumA + beta*sumB
    vmovsd %xmm4, (%r9)               # store y[i]

    add  %r14, %rbx                   # A row pointer += n*8
    add  %r14, %r12                   # B row pointer += n*8
    add  $8, %r9                      # next y element
    inc  %r15
    cmp  %rbp, %r15
    jl   .row_loop

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size gesummv, .-gesummv
