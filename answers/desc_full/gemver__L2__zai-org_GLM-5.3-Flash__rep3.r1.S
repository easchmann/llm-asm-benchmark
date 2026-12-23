# ---------------------------------------------------------------------------
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Computes, in order:
#   1) A = A + u1*v1^T + u2*v2^T
#   2) x = x + beta*A^T*y + z
#   3) w = w + alpha*A*x
#
# GNU assembler, AT&T syntax, System V AMD64.
# Uses AVX/AVX2 (256-bit), no AVX-512, no external calls.
#
# Register allocation:
#   r10 = n          rbx = A          r12 = u1, later x
#   r13 = v1, later y                 r14 = u2, later w
#   r15 = v2, later z
#   ymm6 = beta broadcast  (never clobbered)
#   ymm7 = alpha broadcast (never clobbered)
# ---------------------------------------------------------------------------
    .text
    .globl  gemver
    .type   gemver, @function

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Integer args: n=%rdi, A=%rsi, u1=%rdx, v1=%rcx, u2=%r8, v2=%r9
    # Stack args (after 6 pushes + return address):
    #   w = 56(%rsp), x = 64(%rsp), y = 72(%rsp), z = 80(%rsp)
    # FP args: alpha = %xmm0, beta = %xmm1
    movq    %rdi, %r10
    movq    %rsi, %rbx
    movq    %rdx, %r12
    movq    %rcx, %r13
    movq    %r8,  %r14
    movq    %r9,  %r15

    # Save alpha and beta broadcasts before anything can clobber xmm0/xmm1.
    vbroadcastsd %xmm0, %ymm7          # ymm7 = alpha (all lanes)
    vbroadcastsd %xmm1, %ymm6          # ymm6 = beta  (all lanes)

# ===========================================================================
# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ===========================================================================
    movq    %r10, %rdi                 # row counter
    movq    %rbx, %rax                 # rax = running row pointer of A
.Lrow1:
    vbroadcastsd (%r12), %ymm0         # ymm0 = u1[i]
    vbroadcastsd (%r14), %ymm1         # ymm1 = u2[i]

    xorl    %edx, %edx                 # rdx = byte offset in row
    movq    %r10, %rcx
    shrq    $2, %rcx                   # full 4-double chunks
    jz      .Ltail1
.Lvec1:
    vmovupd (%r13,%rdx), %ymm2         # v1[j..j+3]
    vmovupd (%r15,%rdx), %ymm3         # v2[j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm4        # u1[i]*v1[j..]
    vmulpd  %ymm3, %ymm1, %ymm5        # u2[i]*v2[j..]
    vaddpd  %ymm5, %ymm4, %ymm4        # rank-1 contributions
    vaddpd  (%rax,%rdx), %ymm4, %ymm2  # + A[i][j..]
    vmovupd %ymm2, (%rax,%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec1
.Ltail1:
    movq    %r10, %rcx
    andq    $3, %rcx                   # remainder elements
    jz      .Ladv1
.Ls1:
    vmovsd  (%r13,%rdx), %xmm2         # v1[j]
    vmovsd  (%r15,%rdx), %xmm3         # v2[j]
    vmulsd  %xmm2, %xmm0, %xmm4        # u1[i]*v1[j]
    vmulsd  %xmm3, %xmm1, %xmm5        # u2[i]*v2[j]
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  (%rax,%rdx), %xmm4, %xmm2
    vmovsd  %xmm2, (%rax,%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ls1
.Ladv1:
    addq    $8, %r12                   # next u1 element
    addq    $8, %r14                   # next u2 element
    leaq    (%rax,%r10,8), %rax        # advance to next row of A
    decq    %rdi
    jnz     .Lrow1

# ===========================================================================
# Step 2a: x[i] += z[i]      (r12 = x, r15 = z; ymm7/ymm6 preserved)
# ===========================================================================
    movq    64(%rsp), %r12             # r12 = x
    movq    80(%rsp), %r15             # r15 = z
    xorl    %edx, %edx
    movq    %r10, %rcx
    shrq    $2, %rcx
    jz      .Ltail2a
.Lvec2a:
    vmovupd (%r12,%rdx), %ymm0
    vaddpd  (%r15,%rdx), %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec2a
.Ltail2a:
    movq    %r10, %rcx
    andq    $3, %rcx
    jz      .Ldone2a
.Ls2a:
    vmovsd  (%r12,%rdx), %xmm0
    vaddsd  (%r15,%rdx), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ls2a
.Ldone2a:

# ===========================================================================
# Step 2b: x[k] += beta * y[j] * A[j][k],  for each row j of A
# (column-oriented accumulation via row-wise AXPY); ymm6 = beta broadcast
# ===========================================================================
    movq    72(%rsp), %r13             # r13 = y
    movq    %rbx, %rax                 # rax = running row pointer of A
    movq    %r10, %rdi                 # row counter
.L2j:
    vbroadcastsd (%r13), %ymm1         # ymm1 = y[j]
    vmulpd  %ymm6, %ymm1, %ymm1        # ymm1 = beta*y[j] (low lane = scalar)

    xorl    %edx, %edx
    movq    %r10, %rcx
    shrq    $2, %rcx
    jz      .Ltail2b
.Lvec2b:
    vmovupd (%rax,%rdx), %ymm3         # A[j][k..k+3]
    vmulpd  %ymm1, %ymm3, %ymm3        # beta*y[j]*A[j][k..]
    vaddpd  (%r12,%rdx), %ymm3, %ymm2
    vmovupd %ymm2, (%r12,%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec2b
.Ltail2b:
    movq    %r10, %rcx
    andq    $3, %rcx
    jz      .Ladv2b
.Ls2b:
    vmovsd  (%rax,%rdx), %xmm3         # A[j][k]
    vmulsd  %xmm1, %xmm3, %xmm3        # * (beta*y[j])
    vaddsd  (%r12,%rdx), %xmm3, %xmm4
    vmovsd  %xmm4, (%r12,%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ls2b
.Ladv2b:
    addq    $8, %r13                   # next y element
    leaq    (%rax,%r10,8), %rax        # next row of A
    decq    %rdi
    jnz     .L2j

# ===========================================================================
# Step 3: w[i] += alpha * sum_j A[i][j]*x[j];  ymm7 = alpha broadcast
# ===========================================================================
    movq    56(%rsp), %r14             # r14 = w
    movq    %rbx, %rax                 # rax = running row pointer of A
    movq    %r10, %rdi                 # row counter
.L3i:
    vpxor   %ymm4, %ymm4, %ymm4        # accumulator (all 4 lanes zeroed)
    xorl    %edx, %edx
    movq    %r10, %rcx
    shrq    $2, %rcx
    jz      .Ltail3
.Lvec3:
    vmovupd (%rax,%rdx), %ymm2         # A[i][j..j+3]
    vmulpd  (%r12,%rdx), %ymm2, %ymm2  # * x[j..j+3]
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec3
.Ltail3:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm4, %xmm5, %xmm5        # [d0+d2, d1+d3]
    vhaddpd %xmm5, %xmm5, %xmm5        # low lane = horizontal sum (dot product)
    movq    %r10, %rcx
    andq    $3, %rcx
    jz      .Lhave3
    vpxor   %xmm2, %xmm2, %xmm2
.Ls3:
    vmovsd  (%rax,%rdx), %xmm3         # A[i][j]
    vmulsd  (%r12,%rdx), %xmm3, %xmm3  # * x[j]
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ls3
    vaddsd  %xmm2, %xmm5, %xmm5        # add scalar-remainder dot contribution
.Lhave3:
    vmulsd  %xmm7, %xmm5, %xmm5        # dot * alpha
    vaddsd  (%r14), %xmm5, %xmm5       # + w[i]
    vmovsd  %xmm5, (%r14)
    addq    $8, %r14                   # next w element
    leaq    (%rax,%r10,8), %rax        # next row of A
    decq    %rdi
    jnz     .L3i

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
