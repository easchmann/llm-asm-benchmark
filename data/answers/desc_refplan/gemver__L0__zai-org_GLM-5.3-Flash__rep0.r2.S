# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (256-bit) with 4-wide double vectors and scalar tails.
#
# Note: VEX.128 scalar arithmetic (e.g. vaddsd) zeroes the upper bits of the
# destination YMM register, so scalar tail products are accumulated in a
# separate xmm register and combined after the vector-lane reduction.

    .text
    .globl gemver
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack args after 6 pushes (48 bytes): w at 56, x at 64, y at 72, z at 80.
    movq    %rdi, %rbp              # rbp  = n (never changes)
    movq    %rcx, %r10              # r10  = v1 (only needed in step 1)
    movq    72(%rsp), %rbx          # rbx  = y
    movq    %rsi, %r13              # r13  = current row of A
    salq    $3, %rdi                # rdi  = 8*n = row stride in bytes
    movq    %rbp, %r15
    andq    $-4, %r15               # r15  = n & ~3 (vector loop bound)

# ------------------------------------------------------------------
# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ------------------------------------------------------------------
    xorq    %r14, %r14              # i = 0
.Lp1row:
    vmovsd  (%rdx,%r14,8), %xmm2    # u1[i]
    vbroadcastsd %xmm2, %ymm2
    vmovsd  (%r8,%r14,8), %xmm3     # u2[i]
    vbroadcastsd %xmm3, %ymm3
    movq    %r13, %rax              # rax = &A[i][0]
    xorl    %ecx, %ecx              # j = 0
.Lp1vec:
    cmpq    %r15, %rcx
    jae     .Lp1tail
    vmovupd (%rax), %ymm4
    vmulpd  (%r10,%rcx,8), %ymm2, %ymm5   # u1[i]*v1[j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  (%r9,%rcx,8), %ymm3, %ymm6   # u2[i]*v2[j..j+3]
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %rax
    addq    $4, %rcx
    jmp     .Lp1vec
.Lp1tail:
    cmpq    %rbp, %rcx
    jae     .Lp1next
    vmovsd  (%rax), %xmm4
    vmulsd  (%r10,%rcx,8), %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  (%r9,%rcx,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rax
    addq    $1, %rcx
    jmp     .Lp1tail
.Lp1next:
    addq    %rdi, %r13
    incq    %r14
    cmpq    %rbp, %r14
    jb      .Lp1row

# ------------------------------------------------------------------
# Step 2: x[i] += beta * sum_j A[j][i] * y[j]
#         processed row by row: for row r, t = beta*y[r] (broadcast),
#         x[c] += t * A[r][c] for all c.
# ------------------------------------------------------------------
    movq    64(%rsp), %r11          # r11 = x
    movq    %rsi, %r13              # r13 = A base
    xorq    %r14, %r14              # r = 0
.Lp2row:
    vmovsd  (%rbx,%r14,8), %xmm2    # y[r]
    vmulsd  %xmm1, %xmm2, %xmm2     # beta * y[r]
    vbroadcastsd %xmm2, %ymm2
    movq    %r13, %rax              # rax = &A[r][0]
    xorl    %ecx, %ecx              # c = 0
.Lp2vec:
    cmpq    %r15, %rcx
    jae     .Lp2tail
    vmulpd  (%rax), %ymm2, %ymm4          # A[r][c..c+3] * t
    vaddpd  (%r11,%rcx,8), %ymm4, %ymm4   # += x[c..c+3]
    vmovupd %ymm4, (%r11,%rcx,8)
    addq    $32, %rax
    addq    $4, %rcx
    jmp     .Lp2vec
.Lp2tail:
    cmpq    %rbp, %rcx
    jae     .Lp2next
    vmulsd  (%rax), %xmm2, %xmm6
    vaddsd  (%r11,%rcx,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rcx,8)
    addq    $8, %rax
    addq    $1, %rcx
    jmp     .Lp2tail
.Lp2next:
    addq    %rdi, %r13
    incq    %r14
    cmpq    %rbp, %r14
    jb      .Lp2row

# ------------------------------------------------------------------
# Step 3: x[i] += z[i]
# ------------------------------------------------------------------
    movq    80(%rsp), %r12          # r12 = z
    xorl    %ecx, %ecx
.Lp3vec:
    cmpq    %r15, %rcx
    jae     .Lp3tail
    vmovupd (%r11,%rcx,8), %ymm4
    vaddpd  (%r12,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rcx,8)
    addq    $4, %rcx
    jmp     .Lp3vec
.Lp3tail:
    cmpq    %rbp, %rcx
    jae     .Lp3done
    vmovsd  (%r11,%rcx,8), %xmm4
    vaddsd  (%r12,%rcx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rcx,8)
    addq    $1, %rcx
    jmp     .Lp3tail
.Lp3done:

# ------------------------------------------------------------------
# Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
# ------------------------------------------------------------------
    movq    56(%rsp), %r10          # r10 = w
    movq    %rsi, %r13              # r13 = A base
    xorq    %r14, %r14              # i = 0
.Lp4row:
    movq    %r13, %rax              # rax = &A[i][0]
    xorl    %ecx, %ecx              # j = 0
    vxorpd  %ymm3, %ymm3, %ymm3     # vector accumulator (all 4 lanes)
    vxorpd  %xmm2, %xmm2, %xmm2     # scalar tail accumulator
.Lp4vec:
    cmpq    %r15, %rcx
    jae     .Lp4tail
    vmovupd (%rax), %ymm4
    vmulpd  (%r11,%rcx,8), %ymm4, %ymm4   # A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $32, %rax
    addq    $4, %rcx
    jmp     .Lp4vec
.Lp4tail:
    cmpq    %rbp, %rcx
    jae     .Lp4red
    vmovsd  (%rax), %xmm4
    vmulsd  (%r11,%rcx,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # accumulate in xmm2 (not in ymm3!)
    addq    $8, %rax
    addq    $1, %rcx
    jmp     .Lp4tail
.Lp4red:
    vextractf128 $1, %ymm3, %xmm4   # [a3, a2]
    vaddpd  %xmm4, %xmm3, %xmm5     # [a0+a2, a1+a3]
    vpermilpd $1, %xmm5, %xmm4      # [a1+a3, a0+a2]
    vaddsd  %xmm4, %xmm5, %xmm5     # a0+a1+a2+a3
    vaddsd  %xmm2, %xmm5, %xmm5     # + scalar tail products
    vmulsd  %xmm0, %xmm5, %xmm5     # * alpha
    vaddsd  (%r10,%r14,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%r14,8)
    addq    %rdi, %r13
    incq    %r14
    cmpq    %rbp, %r14
    jb      .Lp4row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
