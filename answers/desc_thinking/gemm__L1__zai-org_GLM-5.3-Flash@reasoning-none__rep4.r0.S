#
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Row-major matrices: A is ni x nk, B is nk x nj, C is ni x nj.
# Per row i of C:
#     C[i][j] <- beta * C[i][j]                     for all j
#     C[i][j] <- C[i][j] + alpha*A[i][k]*B[k][j]     for k = 0..nk-1, all j
#
# System V AMD64 arguments:
#   rdi  = ni      xmm0 = alpha
#   rsi  = nj      xmm1 = beta
#   rdx  = nk
#   rcx  = C
#   r8   = A
#   r9   = B
#
# Uses only AVX instructions (works on AVX2 hosts as well).
# Each multiply/add is rounded separately, exactly matching the
# reference scalar evaluation order  C + (alpha*A[i][k])*B[k][j].
#

    .text
    .p2align 4
    .globl gemm
    .type  gemm, @function

gemm:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp

    # Stash alpha/beta in memory so they can be broadcast with the
    # AVX1 memory-form vbroadcastsd (8-byte loads, alignment-safe).
    vmovsd %xmm0, 8(%rsp)              # alpha
    vmovsd %xmm1, 0(%rsp)              # beta
    vbroadcastsd 8(%rsp), %ymm10       # ymm10 = alpha in all lanes
    vbroadcastsd 0(%rsp), %ymm11       # ymm11 = beta in all lanes

    mov    %rsi, %r12                  # r12 = nj
    mov    %rdx, %r13                  # r13 = nk
    mov    %r9,  %r14                  # r14 = B base pointer
    mov    %rcx, %rbx                  # rbx = C, current row pointer
    mov    %r12, %r15
    shl    $3,   %r15                  # r15 = 8*nj (row stride of B and C)
    mov    %r13, %rbp
    shl    $3,   %rbp                  # rbp = 8*nk (row stride of A)

.Lrow_loop:                            # rdi = remaining rows
    mov    %r14, %r9                   # r9  = B + 8*j  (current column base)
    mov    %rbx, %r10                  # r10 = C + 8*j  (current column)

    mov    %r12, %rsi
    shr    $2,   %rsi                  # number of full 4-wide chunks
    jz     .Ltail

    #------------------------------------------------------------------
    # Vector part: process C row 4 doubles at a time, accumulator kept
    # in ymm0 across the whole k loop.
    #------------------------------------------------------------------
.Lchunk_loop:
    # acc = beta * C[i][j .. j+3]
    vmovupd (%r10), %ymm0
    vmulpd  %ymm11, %ymm0, %ymm0

    mov    %r8,  %rax                  # rax = &A[i][0], walks k
    mov    %r9,  %r11                  # r11 = &B[k][j],  walks k with stride 8*nj
    mov    %r13, %rcx                  # k = nk
.Lk_loop:
    vbroadcastsd (%rax), %ymm1          # A[i][k] -> all lanes
    vmulpd %ymm10, %ymm1, %ymm1         # t = alpha * A[i][k]
    vmovupd (%r11), %ymm2               # B[k][j .. j+3]
    vmulpd %ymm1,  %ymm2, %ymm2         # t * B[k][j .. j+3]
    vaddpd %ymm2,  %ymm0, %ymm0         # acc += t * B
    add    $8,   %rax                  # next k
    add    %r15, %r11                  # next B row
    dec    %rcx
    jnz    .Lk_loop

    vmovupd %ymm0, (%r10)
    add    $32,  %r10                  # next C chunk
    add    $32,  %r9                   # next B chunk (columns)
    dec    %rsi
    jnz    .Lchunk_loop

    #------------------------------------------------------------------
    # Scalar tail: up to 3 leftover columns (uses low lanes of the
    # broadcast registers as the scalar alpha / beta).
    #------------------------------------------------------------------
.Ltail:
    mov    %r12, %rsi
    and    $3,   %rsi
    jz     .Lnext_row
.Ltail_loop:
    vmulsd (%r10), %xmm11, %xmm3        # acc = beta * C[i][j]
    mov    %r8,  %rax
    mov    %r9,  %r11
    mov    %r13, %rcx
.Ltail_k:
    vmulsd (%rax), %xmm10, %xmm4        # t = alpha * A[i][k]
    vmulsd (%r11), %xmm4,  %xmm4        # t *= B[k][j]
    vaddsd %xmm4,  %xmm3,  %xmm3        # acc += t
    add    $8,   %rax
    add    %r15, %r11
    dec    %rcx
    jnz    .Ltail_k

    vmovsd %xmm3, (%r10)
    add    $8,   %r10                  # next C column
    add    $8,   %r9                   # next B column
    dec    %rsi
    jnz    .Ltail_loop

.Lnext_row:
    add    %r15, %rbx                  # advance to next C row
    add    %rbp, %r8                   # advance to next A row
    dec    %rdi
    jnz    .Lrow_loop

    vzeroupper
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
