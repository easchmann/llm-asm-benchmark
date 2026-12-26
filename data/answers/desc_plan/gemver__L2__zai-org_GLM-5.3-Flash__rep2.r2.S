# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Phase 1: A = A + u1*v1^T + u2*v2^T
# Phase 2: x = x + beta * A^T * y   (row-wise accumulation of A^T*y), then x += z
# Phase 3: w = w + alpha * A * x

# System V args:
#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   xmm0 = alpha, xmm1 = beta
#   stack args: w, x, y, z
#
# Note: alpha is kept in xmm7 for the entire function (xmm0-xmm5 / ymm0-ymm5
# are used as scratch in the loops, so xmm5 cannot hold alpha).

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
    # after 6 pushes: return address at 48(%rsp), stack args at 56(%rsp)..
    movq    56(%rsp), %rbx          # w
    movq    64(%rsp), %rbp          # x
    movq    72(%rsp), %r12          # y
    movq    80(%rsp), %r13          # z
    pushq   %rcx                    # save v1 base on stack; rcx becomes scratch
    vmovapd %xmm0, %xmm7            # alpha (persistent, never clobbered)
    vmovapd %xmm1, %xmm6            # beta

# ----------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ----------------------------------------------------------------
    xorq    %r14, %r14              # i
.Lp1row:
    # row base of A: r15 = A + i*n*8
    movq    %r14, %r15
    imulq   %rdi, %r15
    shlq    $3, %r15
    addq    %rsi, %r15
    # broadcast u1[i], u2[i]
    vmovsd  (%rdx,%r14,8), %xmm0
    vbroadcastsd %xmm0, %ymm4
    vmovsd  (%r8,%r14,8), %xmm0
    vbroadcastsd %xmm0, %ymm5
    # cursors: r15 = A row, r10 = v1, r11 = v2
    movq    (%rsp), %r10            # v1 base (saved copy; rcx is clobbered by tails)
    movq    %r9, %r11               # v2 base
    # vector loop: 4 doubles per iteration
    movq    %rdi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lp1vtail
.Lp1v:
    vmovupd (%r15), %ymm2
    vfmadd231pd (%r10), %ymm4, %ymm2    # += u1[i]*v1[j]
    vfmadd231pd (%r11), %ymm5, %ymm2    # += u2[i]*v2[j]
    vmovupd %ymm2, (%r15)
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %r15
    decq    %rax
    jnz     .Lp1v
.Lp1vtail:
    movq    %rdi, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lp1next
.Lp1t:
    vmovsd  (%r10), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%r15), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %r15
    decq    %rcx
    jnz     .Lp1t
.Lp1next:
    incq    %r14
    cmpq    %rdi, %r14
    jl      .Lp1row

# ----------------------------------------------------------------
# Phase 2: x = x + beta * A^T * y   (accumulate row-wise), then x += z
# ----------------------------------------------------------------
    xorq    %r14, %r14              # j
.Lp2row:
    # t = beta * y[j], broadcast
    vmovsd  (%r12,%r14,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0
    # row base of A: r15 = A + j*n*8
    movq    %r14, %r15
    imulq   %rdi, %r15
    shlq    $3, %r15
    addq    %rsi, %r15
    movq    %rbp, %r10              # px = x base
    # vector loop
    movq    %rdi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lp2vtail
.Lp2v:
    vmovupd (%r10), %ymm1
    vfmadd231pd (%r15), %ymm0, %ymm1   # x[i] += t * A[j][i]
    vmovupd %ymm1, (%r10)
    addq    $32, %r10
    addq    $32, %r15
    decq    %rax
    jnz     .Lp2v
.Lp2vtail:
    movq    %rdi, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lp2next
.Lp2t:
    vmovsd  (%r10), %xmm1
    vmulsd  (%r15), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    addq    $8, %r10
    addq    $8, %r15
    decq    %rcx
    jnz     .Lp2t
.Lp2next:
    incq    %r14
    cmpq    %rdi, %r14
    jl      .Lp2row

    # x += z
    movq    %rbp, %r10
    movq    %r13, %r11
    movq    %rdi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lzvtail
.Lzv:
    vmovupd (%r10), %ymm1
    vaddpd  (%r11), %ymm1, %ymm1
    vmovupd %ymm1, (%r10)
    addq    $32, %r10
    addq    $32, %r11
    decq    %rax
    jnz     .Lzv
.Lzvtail:
    movq    %rdi, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lzdone
.Lzt:
    vmovsd  (%r10), %xmm0
    vaddsd  (%r11), %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Lzt
.Lzdone:

# ----------------------------------------------------------------
# Phase 3: w[i] += alpha * dot(A row i, x)
# ----------------------------------------------------------------
    xorq    %r14, %r14              # i
.Lp3row:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    vxorpd  %xmm1, %xmm1, %xmm1     # scalar-tail accumulator
    # row base of A: r15 = A + i*n*8
    movq    %r14, %r15
    imulq   %rdi, %r15
    shlq    $3, %r15
    addq    %rsi, %r15
    movq    %rbp, %r10              # px = x base (restarted every row)
    # vector loop
    movq    %rdi, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lp3vtail
.Lp3v:
    vmovupd (%r15), %ymm2
    vfmadd231pd (%r10), %ymm2, %ymm0
    addq    $32, %r15
    addq    $32, %r10
    decq    %rax
    jnz     .Lp3v
.Lp3vtail:
    movq    %rdi, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lp3red
.Lp3t:
    vmovsd  (%r15), %xmm2
    vmulsd  (%r10), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %r15
    addq    $8, %r10
    decq    %rcx
    jnz     .Lp3t
.Lp3red:
    # horizontal reduction of ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm7, %xmm2, %xmm2     # * alpha  (xmm7 holds alpha throughout)
    vmovsd  (%rbx), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx)
    addq    $8, %rbx
    incq    %r14
    cmpq    %rdi, %r14
    jl      .Lp3row

    vzeroupper
    popq    %rcx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gemver, .-gemver
