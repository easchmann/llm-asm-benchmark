.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)
#
# System V AMD64 calling convention:
# %rdi = n
# %rsi = alpha (in xmm0)
# %rdx = beta (in xmm1)
# %rcx = A
# %r8  = u1
# %r9  = v1
# %r10 = u2
# %r11 = v2
# %r12 = w
# %r13 = x
# %r14 = y
# %r15 = z

# After this function:
# 1. A += u1 * v1^T + u2 * v2^T
# 2. x += beta * (A^T * y) + z
# 3. w += alpha * (A * x)

gemver:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up stack frame
    movq    %rsp, %rbp
    subq    $48, %rsp

    # Save alpha (xmm0) and beta (xmm1) to stack
    movsd   %xmm0, 16(%rbp)    # alpha
    movsd   %xmm1, 24(%rbp)    # beta

    # Save arguments
    movq    %rdi, %r15         # n
    movq    %rcx, %rbx         # A
    movq    %r8,  %r12         # u1
    movq    %r9,  %r13         # v1
    movq    %r10, %r14         # u2
    movq    %r11, %rdx         # v2
    # w  was %r12 but we overwrote it; need to save w pointer
    # Let me re-do this more carefully.

    # Let me restart with cleaner register allocation.

# Clean restart:
# Arguments:
#   %rdi = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = A
#   %r8  = u1
#   %r9  = v1
#   %r10 = u2
#   %r11 = v2
#   %r12 = w
#   %r13 = x
#   %r14 = y
#   %r15 = z

# Let's use:
#   %rax = n
#   %rbx = A
#   %rcx = u1
#   %rdi = v1
#   %rsi = u2
#   %rdx = v2
#   %r8  = w
#   %r9  = x
#   %r10 = y
#   %r11 = z
#   %r12 = loop counter i
#   %r13 = loop counter j
#   %r14 = temp1
#   %r15 = temp2
#   %xmm0 = alpha
#   %xmm1 = beta

# But we need to be careful about which registers we clobber.

# Let me just write it step by step carefully.

# Actually, let me start over from the beginning with a clean implementation.

# I'll restructure the whole function.

# The key insight: we need to be very careful with register usage.

# Let me use the following convention throughout:
#   %rax = n
#   %rbx = A pointer
#   %rcx = u1 pointer
#   %rdi = v1 pointer
#   %rsi = u2 pointer
#   %rdx = v2 pointer
#   %r8  = w pointer
#   %r9  = x pointer
#   %r10 = y pointer
#   %r11 = z pointer
#   %r12 = i (row index)
#   %r13 = j (col index)
#   %r14 = temp ptr 1
#   %r15 = temp ptr 2
#   %xmm0 = alpha
#   %xmm1 = beta

# Step 1: A += outer(u1,v1) + outer(u2,v2)
#   for i = 0 to n-1:
#     for j = 0 to n-1:
#       A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]

# Step 2: x += beta * (A^T * y) + z
#   for i = 0 to n-1:
#     sum = 0
#     for j = 0 to n-1:
#       sum += A[j*n+i] * y[j]
#     x[i] += beta * sum + z[i]

# Step 3: w += alpha * (A * x)
#   for i = 0 to n-1:
#     sum = 0
#     for j = 0 to n-1:
#       sum += A[i*n+j] * x[j]
#     w[i] += alpha * sum

# Now let me write the actual code:

# Since my initial save was messy, let me just pop and redo.
# Actually, I already pushed registers. Let me just continue from where I am.

# I've already saved %rbp, %rbx, %r12, %r13, %r14, %r15
# I've set %rbp = %rsp - 48
# I've saved alpha to 16(%rbp) and beta to 24(%rbp)

# But I also did some movs that may have corrupted things. Let me just be very explicit.

# Let me reload from the original argument registers where possible,
# but those may be clobbered. The safest approach is to save all pointers at the start.

# Since I've already messed up, let me just restart the function body cleanly.
# I'll pop what I pushed and start fresh.

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    # Fresh start
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    subq    $64, %rsp

    # Save all pointer arguments
    movq    %rdi, 8(%rbp)       # n
    movq    %rcx, 16(%rbp)      # A
    movq    %r8,  24(%rbp)      # u1
    movq    %r9,  32(%rbp)      # v1
    movq    %r10, 40(%rbp)      # u2
    movq    %r11, 48(%rbp)      # v2
    movq    %r12, 56(%rbp)      # w
    movq    %r13, -8(%rbp)      # x
    movq    %r14, -16(%rbp)     # y
    movq    %r15, -24(%rbp)     # z
    movsd   %xmm0, -32(%rbp)    # alpha
    movsd   %xmm1, -40(%rbp)    # beta

    # Now load into working registers
    movq    8(%rbp), %rax       # n
    movq    16(%rbp), %rbx      # A
    movq    24(%rbp), %rcx      # u1
    movq    32(%rbp), %rdi      # v1
    movq    40(%rbp), %rsi      # u2
    movq    48(%rbp), %rdx      # v2
    movq    56(%rbp), %r8       # w
    movq    -8(%rbp), %r9       # x
    movq    -16(%rbp), %r10     # y
    movq    -24(%rbp), %r11     # z
    movsd   -32(%rbp), %xmm0    # alpha
    movsd   -40(%rbp), %xmm1    # beta

    # ============================================================
    # Step 1: A += outer(u1,v1) + outer(u2,v2)
    # ============================================================
    xorq    %r12, %r12          # i = 0

.L1_outer:
    # Load u1[i] and u2[i]
    movsd   (%rcx,%r12,8), %xmm2    # u1[i]
    movsd   (%rsi,%r12,8), %xmm3    # u2[i]

    # Compute base of row i in A: A + i*n*8
    lea     (%rbx,%r12,%rax,8), %r14   # r14 = &A[i*n]

    xorq    %r13, %r13          # j = 0

.L1_inner:
    # Load v1[j] and v2[j]
    movsd   (%rdi,%r13,8), %xmm4    # v1[j]
    movsd   (%rdx,%r13,8), %xmm5    # v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm2, %xmm4            # xmm4 = u1[i] * v1[j]
    mulsd   %xmm3, %xmm5            # xmm5 = u2[i] * v2[j]
    addsd   %xmm4, %xmm5            # xmm5 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n+j] += xmm5
    addsd   (%r14,%r13,8), %xmm5    # xmm5 += A[i*n+j]
    movsd   %xmm5, (%r14,%r13,8)    # store back

    incq    %r13
    cmpq    %rax, %r13
    jne     .L1_inner

    incq    %r12
    cmpq    %rax, %r12
    jne     .L1_outer

    # ============================================================
    # Step 2: x += beta * (A^T * y) + z
    # ============================================================
    xorq    %r12, %r12          # i = 0

.L2_outer:
    # Compute t = A^T * y, component i: t = sum_{j=0}^{n-1} A[j*n+i] * y[j]
    pxor    %xmm2, %xmm2        # sum = 0

    xorq    %r13, %r13          # j = 0

.L2_inner:
    # A[j*n + i] is at A + j*n*8 + i*8
    lea     (%rbx,%r13,%rax,8), %r14   # r14 = &A[j*n]
    movsd   (%r14,%r12,8), %xmm3       # A[j*n+i]
    movsd   (%r10,%r13,8), %xmm4       # y[j]
    mulsd   %xmm3, %xmm4               # A[j*n+i] * y[j]
    addsd   %xmm4, %xmm2               # sum += ...

    incq    %r13
    cmpq    %rax, %r13
    jne     .L2_inner

    # Now xmm2 = t (the dot product)
    # x[i] += beta * t + z[i]
    mulsd   %xmm1, %xmm2            # beta * t
    movsd   (%r11,%r12,8), %xmm3    # z[i]
    addsd   %xmm3, %xmm2            # beta*t + z[i]
    addsd   (%r9,%r12,8), %xmm2     # += x[i]
    movsd   %xmm2, (%r9,%r12,8)     # store back to x[i]

    incq    %r12
    cmpq    %rax, %r12
    jne     .L2_outer

    # ============================================================
    # Step 3: w += alpha * (A * x)
    # Note: x has been updated in step 2
    # ============================================================
    xorq    %r12, %r12          # i = 0

.L3_outer:
    # Compute (A*x)[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    pxor    %xmm2, %xmm2        # sum = 0

    lea     (%rbx,%r12,%rax,8), %r14   # r14 = &A[i*n]

    xorq    %r13, %r13          # j = 0

.L3_inner:
    movsd   (%r14,%r13,8), %xmm3    # A[i*n+j]
    movsd   (%r9,%r13,8), %xmm4     # x[j]
    mulsd   %xmm3, %xmm4            # A[i*n+j] * x[j]
    addsd   %xmm4, %xmm2            # sum += ...

    incq    %r13
    cmpq    %rax, %r13
    jne     .L3_inner

    # w[i] += alpha * sum
    mulsd   %xmm0, %xmm2            # alpha * sum
    addsd   (%r8,%r12,8), %xmm2     # += w[i]
    movsd   %xmm2, (%r8,%r12,8)     # store back

    incq    %r12
    cmpq    %rax, %r12
    jne     .L3_outer

    # ============================================================
    # Epilogue
    # ============================================================
    leave
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
