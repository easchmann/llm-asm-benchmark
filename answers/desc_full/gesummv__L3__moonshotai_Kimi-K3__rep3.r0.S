# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Computes y[i] = alpha * sum_j(A[i][j]*x[j]) + beta * sum_j(B[i][j]*x[j])
#
# System V AMD64 arguments:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Register use inside:
#   r10 = pointer to current row of A (advances by n*8 per row)
#   rcx = pointer to current row of B (reused; tmp not needed)
#   r11 = row index i
#   rax = column index j
#   rdx = scratch (remaining column count)
#   ymm4 / ymm5 = vector accumulators for A.x and B.x

    .text
    .p2align 4
    .globl gesummv
    .type gesummv, @function

gesummv:
    movq %rsi, %r10               # r10 = &A[0][0]
    movq %rdx, %rcx               # rcx = &B[0][0]

    xorq %r11, %r11               # i = 0
.Lrow_loop:
    cmpq %rdi, %r11
    jge .Ldone

    vxorpd %ymm4, %ymm4, %ymm4    # accA = 0
    vxorpd %ymm5, %ymm5, %ymm5    # accB = 0
    xorq %rax, %rax               # j = 0

    # Vector loop: process 4 columns per iteration
.Lvec_loop:
    movq %rdi, %rdx
    subq %rax, %rdx               # remaining = n - j
    cmpq $4, %rdx
    jl .Lvec_tail

    vmovupd (%r10,%rax,8), %ymm6  # A[i][j..j+3]
    vmulpd  (%r8,%rax,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4   # accA += A[i][j..j+3] * x[j..j+3]

    vmovupd (%rcx,%rax,8), %ymm7  # B[i][j..j+3]
    vmulpd  (%r8,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5   # accB += B[i][j..j+3] * x[j..j+3]

    addq $4, %rax
    jmp .Lvec_loop

.Lvec_tail:
    # Horizontal sum of ymm4 -> xmm4
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4

    # Horizontal sum of ymm5 -> xmm5
    vextractf128 $1, %ymm5, %xmm6
    vaddpd %xmm6, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5

    # Scalar loop for the remaining columns
.Lscalar_loop:
    cmpq %rdi, %rax
    jge .Lcombine

    vmovsd (%r10,%rax,8), %xmm6
    vmulsd (%r8,%rax,8), %xmm6, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4    # accA += A[i][j] * x[j]

    vmovsd (%rcx,%rax,8), %xmm7
    vmulsd (%r8,%rax,8), %xmm7, %xmm7
    vaddsd %xmm7, %xmm5, %xmm5    # accB += B[i][j] * x[j]

    incq %rax
    jmp .Lscalar_loop

.Lcombine:
    vmulsd %xmm0, %xmm4, %xmm4    # alpha * (A.x)[i]
    vmulsd %xmm1, %xmm5, %xmm5    # beta  * (B.x)[i]
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%r11,8)    # y[i] = alpha*(A.x)[i] + beta*(B.x)[i]

    incq %r11
    leaq (%r10,%rdi,8), %r10      # advance to next row of A
    leaq (%rcx,%rdi,8), %rcx      # advance to next row of B
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
