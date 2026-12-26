# -----------------------------------------------------------------------------
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
#   C = alpha * A * B + beta * C
#
#   A: ni x nk   (row-major)      element (i,k) at A[i*nk + k]
#   B: nk x nj   (row-major)      element (k,j) at B[k*nj + j]
#   C: ni x nj   (row-major)      element (i,j) at C[i*nj + j]
#
# System V AMD64 calling convention:
#   %rdi = ni, %rsi = nj, %rdx = nk
#   %xmm0 = alpha, %xmm1 = beta
#   %rcx = C, %r8 = A, %r9 = B
#
# Strategy: for every row i of C, accumulate the row-vector product
# acc[j] = sum_k A[i,k]*B[k,j] in ymm accumulators (blocking 16 columns of j
# at a time), then store alpha*acc + beta*C[i,j].  Leftover columns are done
# with a 4-wide vector loop and finally a scalar loop.
# -----------------------------------------------------------------------------

        .text
        .globl  gemm
        .p2align 4
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp               # scratch space for broadcasting

        movq    %rsi, %r13              # r13 = nj
        movq    %rdx, %r14              # r14 = nk
        movq    %r9,  %r15              # r15 = B
        movq    %r8,  %rbx              # rbx = current row of A (A + i*nk)
        movq    %rcx, %rbp              # rbp = current row of C (C + i*nj)

        movq    %r13, %r9
        shlq    $3, %r9                 # r9  = 8*nj (B row stride, C row stride)
        movq    %r14, %rsi
        shlq    $3, %rsi                # rsi = 8*nk (A row stride)

        # broadcast alpha and beta into ymm registers (low lanes stay usable
        # as scalar alpha/beta for the tail loop)
        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 8(%rsp)
        vbroadcastsd (%rsp), %ymm5       # ymm5 = alpha x4
        vbroadcastsd 8(%rsp), %ymm6      # ymm6 = beta  x4

        testq   %rdi, %rdi
        je      .Ldone

# ------------------------------- row loop ------------------------------------
.Lrow_loop:                              # %rdi = number of rows remaining
        xorl    %r12d, %r12d            # r12 = j (column index) = 0

# ------------------------- 16 columns per iteration --------------------------
.Lblock16:
        movq    %r13, %rax
        subq    %r12, %rax              # rax = nj - j
        cmpq    $16, %rax
        jl      .Ltail4

        vxorpd  %ymm1, %ymm1, %ymm1     # accumulators for columns j..j+15
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4

        movq    %rbx, %r10              # r10 -> A[i][0]
        leaq    (%r15,%r12,8), %r11     # r11 -> B[0][j]
        movq    %r14, %rdx              # rdx = k = nk

.Lkloop16:
        vbroadcastsd (%r10), %ymm0      # ymm0 = A[i][k]
        addq    $8, %r10
        vmulpd  (%r11), %ymm0, %ymm7    # A[i][k] * B[k][j+0..3]
        vaddpd  %ymm7, %ymm1, %ymm1
        vmulpd  32(%r11), %ymm0, %ymm7  # A[i][k] * B[k][j+4..7]
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  64(%r11), %ymm0, %ymm7  # A[i][k] * B[k][j+8..11]
        vaddpd  %ymm7, %ymm3, %ymm3
        vmulpd  96(%r11), %ymm0, %ymm7  # A[i][k] * B[k][j+12..15]
        vaddpd  %ymm7, %ymm4, %ymm4
        addq    %r9, %r11               # next row of B
        decq    %rdx
        jne     .Lkloop16

        # C[i][j..j+15] = alpha*acc + beta*C_old
        vmulpd  %ymm5, %ymm1, %ymm1
        vmulpd  (%rbp,%r12,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1
        vmovupd %ymm1, (%rbp,%r12,8)

        vmulpd  %ymm5, %ymm2, %ymm2
        vmulpd  32(%rbp,%r12,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmovupd %ymm2, 32(%rbp,%r12,8)

        vmulpd  %ymm5, %ymm3, %ymm3
        vmulpd  64(%rbp,%r12,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmovupd %ymm3, 64(%rbp,%r12,8)

        vmulpd  %ymm5, %ymm4, %ymm4
        vmulpd  96(%rbp,%r12,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm4, %ymm4
        vmovupd %ymm4, 96(%rbp,%r12,8)

        addq    $16, %r12
        jmp     .Lblock16

# -------------------------- 4 columns per iteration --------------------------
.Ltail4:
        movq    %r13, %rax
        subq    %r12, %rax              # rax = nj - j
        cmpq    $4, %rax
        jl      .Lscalar

        vxorpd  %ymm1, %ymm1, %ymm1

        movq    %rbx, %r10              # r10 -> A[i][0]
        leaq    (%r15,%r12,8), %r11     # r11 -> B[0][j]
        movq    %r14, %rdx              # rdx = k = nk

.Lkloop4:
        vbroadcastsd (%r10), %ymm0      # ymm0 = A[i][k]
        addq    $8, %r10
        vmulpd  (%r11), %ymm0, %ymm7    # A[i][k] * B[k][j+0..3]
        vaddpd  %ymm7, %ymm1, %ymm1
        addq    %r9, %r11               # next row of B
        decq    %rdx
        jne     .Lkloop4

        vmulpd  %ymm5, %ymm1, %ymm1
        vmulpd  (%rbp,%r12,8), %ymm6, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1
        vmovupd %ymm1, (%rbp,%r12,8)

        addq    $4, %r12
        jmp     .Ltail4

# --------------------------- one column at a time ----------------------------
.Lscalar:
        movq    %r13, %rax
        subq    %r12, %rax              # rax = nj - j
        cmpq    $1, %rax
        jl      .Lrow_end

        vxorpd  %xmm1, %xmm1, %xmm1

        movq    %rbx, %r10              # r10 -> A[i][0]
        leaq    (%r15,%r12,8), %r11     # r11 -> B[0][j]
        movq    %r14, %rdx              # rdx = k = nk

.Lkloop1:
        vmovsd  (%r10), %xmm0           # A[i][k]
        vmulsd  (%r11), %xmm0, %xmm0    # A[i][k] * B[k][j]
        vaddsd  %xmm0, %xmm1, %xmm1
        addq    $8, %r10
        addq    %r9, %r11               # next row of B
        decq    %rdx
        jne     .Lkloop1

        vmulsd  %xmm5, %xmm1, %xmm1     # sum * alpha (xmm5 lane0 = alpha)
        vmulsd  (%rbp,%r12,8), %xmm6, %xmm0   # C_old * beta
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rbp,%r12,8)

        incq    %r12
        jmp     .Lscalar

# -------------------------------- next row -----------------------------------
.Lrow_end:
        addq    %rsi, %rbx              # A row pointer += nk
        addq    %r9,  %rbp              # C row pointer += nj
        decq    %rdi
        jne     .Lrow_loop

.Ldone:
        vzeroupper
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
