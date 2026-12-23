# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Computes, in order:
#   1) A = A + u1*v1^T + u2*v2^T
#   2) x = x + beta * A^T * y   (uses the fully updated A)
#   3) x = x + z
#   4) w = w + alpha * A * x    (uses x after steps 2 and 3)
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX/AVX2 (256-bit),
# double-precision throughout. No AVX-512, no external calls.

    .text
    .globl gemver
    .type  gemver, @function
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack args: return address + 5 pushes = 48 bytes to w.
    #   w at 48(%rsp), x at 56(%rsp), y at 64(%rsp), z at 72(%rsp)
    movq  48(%rsp), %r10            # w
    movq  56(%rsp), %r11            # x
    movq  64(%rsp), %rbx            # y
    movq  72(%rsp), %r12            # z

    vbroadcastsd %xmm0, %ymm0       # alpha in all lanes of ymm0
    vbroadcastsd %xmm1, %ymm1       # beta  in all lanes of ymm1
    movq  %rdi, %r15
    andq  $-4, %r15                 # r15 = n & -4 (vector loop bound)

# -----------------------------------------------------------------------
# Step 1: A = A + u1*v1^T + u2*v2^T
#   for each row i: broadcast u1[i], u2[i];
#   A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
# -----------------------------------------------------------------------
    xorl  %r14d, %r14d              # i = 0
    movq  %rsi, %r13                # r13 = current row of A
.Lstep1_row:
    vbroadcastsd (%rdx,%r14,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%r14,8),  %ymm3   # u2[i]
    xorl  %eax, %eax
.Lstep1_vec:
    vmovupd (%r13,%rax,8), %ymm4        # A[i][j]
    vmovupd (%rcx,%rax,8), %ymm5        # v1[j]
    vmovupd (%r9,%rax,8),  %ymm6        # v2[j]
    vmulpd  %ymm2, %ymm5, %ymm5         # u1[i]*v1[j]
    vmulpd  %ymm3, %ymm6, %ymm6         # u2[i]*v2[j]
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq  $4, %rax
    cmpq  %r15, %rax
    jl    .Lstep1_vec
    movq  %r15, %rax                    # scalar tail
.Lstep1_tail:
    vmovsd (%r13,%rax,8), %xmm4         # A[i][j]
    vmulsd (%rcx,%rax,8), %xmm2, %xmm5  # u1[i]*v1[j]
    vmulsd (%r9,%rax,8),  %xmm3, %xmm6  # u2[i]*v2[j]
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm6, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq  %rax
    cmpq  %rdi, %rax
    jl    .Lstep1_tail
    leaq  (%r13,%rdi,8), %r13           # next row
    incq  %r14
    cmpq  %rdi, %r14
    jl    .Lstep1_row

# -----------------------------------------------------------------------
# Step 2: x = x + beta * A^T * y   (uses the fully updated A)
#   for each row r: t = beta*y[r]; x[c] += t * A[r][c]
# -----------------------------------------------------------------------
    movq  %rsi, %r13
    xorl  %r14d, %r14d
.Lstep2_row:
    vbroadcastsd (%rbx,%r14,8), %ymm2   # y[r]
    vmulpd  %ymm1, %ymm2, %ymm2         # t = beta*y[r]
    xorl  %eax, %eax
.Lstep2_vec:
    vmovupd (%r13,%rax,8), %ymm4        # A[r][c]
    vmulpd  %ymm2, %ymm4, %ymm5         # t*A[r][c]
    vmovupd (%r11,%rax,8), %ymm6        # x[c]
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rax,8)
    addq  $4, %rax
    cmpq  %r15, %rax
    jl    .Lstep2_vec
    movq  %r15, %rax                    # scalar tail
.Lstep2_tail:
    vmulsd (%r13,%rax,8), %xmm2, %xmm5  # t*A[r][c]
    vmovsd (%r11,%rax,8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r11,%rax,8)
    incq  %rax
    cmpq  %rdi, %rax
    jl    .Lstep2_tail
    leaq  (%r13,%rdi,8), %r13
    incq  %r14
    cmpq  %rdi, %r14
    jl    .Lstep2_row

# -----------------------------------------------------------------------
# Step 3: x = x + z
# -----------------------------------------------------------------------
    xorl  %eax, %eax
.Lstep3_vec:
    vmovupd (%r11,%rax,8), %ymm4
    vmovupd (%r12,%rax,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq  $4, %rax
    cmpq  %r15, %rax
    jl    .Lstep3_vec
    movq  %r15, %rax                    # scalar tail
.Lstep3_tail:
    vmovsd (%r11,%rax,8), %xmm4
    vaddsd (%r12,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    incq  %rax
    cmpq  %rdi, %rax
    jl    .Lstep3_tail

# -----------------------------------------------------------------------
# Step 4: w = w + alpha * A * x   (uses the updated x)
#   for each row i: dot = sum_c A[i][c]*x[c], then
#   w[i] = w[i] + alpha*dot
# -----------------------------------------------------------------------
    movq  %rsi, %r13
    xorl  %r14d, %r14d
.Lstep4_row:
    vxorpd %ymm4, %ymm4, %ymm4          # vector accumulator (4 doubles)
    xorl  %eax, %eax
.Lstep4_vec:
    vmovupd (%r13,%rax,8), %ymm5        # A[i][c]
    vmulpd  (%r11,%rax,8), %ymm5, %ymm5 # A[i][c]*x[c]
    vaddpd  %ymm5, %ymm4, %ymm4
    addq  $4, %rax
    cmpq  %r15, %rax
    jl    .Lstep4_vec
    # horizontal reduce of the 4-lane dot product
    vextractf128 $1, %ymm4, %xmm5       # [a2, a3]
    vaddpd  %xmm5, %xmm4, %xmm4         # [a0+a2, a1+a3]
    vhaddpd %xmm4, %xmm4, %xmm4         # both lanes = (a0+a2)+(a1+a3)
    vxorpd  %xmm6, %xmm6, %xmm6         # scalar-tail accumulator
    movq  %r15, %rax
.Lstep4_tail:
    vmovsd (%r13,%rax,8), %xmm7         # A[i][c]
    vmulsd (%r11,%rax,8), %xmm7, %xmm7  # A[i][c]*x[c]
    vaddsd %xmm7, %xmm6, %xmm6
    incq  %rax
    cmpq  %rdi, %rax
    jl    .Lstep4_tail
    vaddsd %xmm6, %xmm4, %xmm4          # full dot product (low lane)
    vmulsd %xmm0, %xmm4, %xmm4          # * alpha
    vaddsd (%r10,%r14,8), %xmm4, %xmm4  # + w[i]
    vmovsd %xmm4, (%r10,%r14,8)
    leaq  (%r13,%rdi,8), %r13
    incq  %r14
    cmpq  %rdi, %r14
    jl    .Lstep4_row

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    vzeroupper
    ret

    .size gemver, .-gemver
