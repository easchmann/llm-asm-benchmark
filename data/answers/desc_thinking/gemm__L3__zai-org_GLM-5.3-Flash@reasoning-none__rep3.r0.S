##############################################################################
# gemm:  C <- beta*C + alpha * A * B
#
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 arguments:
#   ni = %rdi   nj = %rsi   nk = %rdx
#   alpha = %xmm0   beta = %xmm1
#   C = %rcx    A = %r8     B = %r9
#
# All matrices are row-major doubles: A is ni x nk, B is nk x nj, C is ni x nj.
#
# Strategy (loop order i -> k -> j):
#   For every row i of C:
#     pass 1: scale the whole row of C by beta
#     pass 2: for each k, add (alpha * A[i,k]) * B[k,:] to the row.
#   The j-loop uses 4-wide AVX vmulpd/vaddpd (no FMA, no AVX-512),
#   with a scalar tail for nj % 4 columns.
##############################################################################

    .text
    .p2align 4
    .globl gemm
    .type gemm, @function

# stack slots in the frame below the saved registers
.equ BETA,  -48              # copy of beta (%xmm1)
.equ SCALE, -56              # scratch: alpha * A[i,k], broadcast source

gemm:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $24, %rsp

    # alpha stays live in %xmm6; broadcast beta to all 4 lanes
    vmovapd      %xmm0, %xmm6
    vmovsd       %xmm1, BETA(%rbp)
    vbroadcastsd BETA(%rbp), %ymm2          # %ymm2 = beta,beta,beta,beta

    movq  %rsi, %r13
    shrq  $2, %r13                          # %r13 = nj / 4 (full blocks)
    movq  %rsi, %r14
    andq  $3, %r14                          # %r14 = nj % 4 (remainder)
    movq  %rcx, %r12                        # %r12 = current C row base
    movq  %r8,  %rbx                        # %rbx = current A row base

.Lrow_loop:                                  # for i in 0..ni-1  (%rdi counts down)

    # ---------------- pass 1: C row *= beta ----------------
    movq  %r13, %r10
    movq  %r12, %r11                        # %r11 = current column pointer
.Lp1_blocks:
    testq %r10, %r10
    jz    .Lp1_scalar
    vmulpd       (%r11), %ymm2, %ymm0       # beta * C[j..j+3]
    vmovupd      %ymm0, (%r11)
    addq  $32, %r11
    decq  %r10
    jnz   .Lp1_blocks
.Lp1_scalar:
    movq  %r14, %r10
.Lp1_scalar_loop:
    testq %r10, %r10
    jz    .Lp1_done
    vmulsd       (%r11), %xmm2, %xmm4       # beta * C[j]
    vmovsd       %xmm4, (%r11)
    addq  $8, %r11
    decq  %r10
    jnz   .Lp1_scalar_loop
.Lp1_done:

    # ---------------- pass 2: row += alpha*A[i,k]*B[k,:] for all k ----------------
    movq  %r9, %r11                          # %r11 = &B[k][0]
    xorq  %r15, %r15                         # k = 0
.Lk_loop:
    cmpq  %rdx, %r15                         # k < nk ?
    jae   .Lrow_end

    # avec = broadcast( alpha * A[i,k] )
    vmovsd       (%rbx,%r15,8), %xmm3        # A[i,k]
    vmulsd       %xmm6, %xmm3, %xmm3         # alpha * A[i,k]
    vmovsd       %xmm3, SCALE(%rbp)
    vbroadcastsd SCALE(%rbp), %ymm3          # all lanes = alpha*A[i,k]

    # 4-column vector blocks
    movq  %r13, %r10
    movq  %r12, %rax                         # %rax = current C column pointer
    testq %r10, %r10
    jz    .Lp2_scalar
.Lp2_blocks:
    vmulpd       (%r11), %ymm3, %ymm1        # (alpha*A[i,k]) * B[k, j..j+3]
    vmovupd      (%rax), %ymm4
    vaddpd       %ymm1, %ymm4, %ymm4
    vmovupd      %ymm4, (%rax)
    addq  $32, %rax
    addq  $32, %r11
    decq  %r10
    jnz   .Lp2_blocks
.Lp2_scalar:
    # remainder columns (nj % 4), scalar doubles
    movq  %r14, %r10
.Lp2_scalar_loop:
    testq %r10, %r10
    jz    .Lk_next
    vmulsd       (%r11), %xmm3, %xmm5        # (alpha*A[i,k]) * B[k,j]
    vmovsd       (%rax), %xmm4
    vaddsd       %xmm5, %xmm4, %xmm4
    vmovsd       %xmm4, (%rax)
    addq  $8, %rax
    addq  $8, %r11
    decq  %r10
    jnz   .Lp2_scalar_loop
.Lk_next:
    incq  %r15                               # k++
    jmp   .Lk_loop

.Lrow_end:
    # advance A row by nk doubles, C row by nj doubles
    movq  %rdx, %rax
    shlq  $3, %rax
    addq  %rax, %rbx
    movq  %rsi, %rax
    shlq  $3, %rax
    addq  %rax, %r12
    decq  %rdi                               # i--
    jnz   .Lrow_loop

    vzeroupper
    addq  $24, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

    .size gemm, .-gemm
