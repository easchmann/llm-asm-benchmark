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
# %rsi (but alpha is in %xmm0)
# %rdx (but beta is in %xmm1)
# %rcx = A
# %r8  = u1
# %r9  = v1
# %r10 = u2
# %r11 = v2
# %r12 = w
# %r13 = x
# %r14 = y
# %r15 = z

gemver:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %rsi
    pushq   %rdi

    movq    %rsp, %rbp

    # Save all arguments to the stack
    # We'll use a local area. Let's reserve 112 bytes for 14 8-byte slots
    # Actually, let's just save them in specific locations relative to rbp.
    # rbp+8 = n
    # rbp+16 = A
    # rbp+24 = u1
    # rbp+32 = v1
    # rbp+40 = u2
    # rbp+48 = v2
    # rbp+56 = w
    # rbp+64 = x
    # rbp+72 = y
    # rbp+80 = z
    # rbp+88 = alpha (double)
    # rbp+96 = beta (double)

    movq    %rdi, 8(%rbp)       # n
    movq    %rcx, 16(%rbp)      # A
    movq    %r8,  24(%rbp)      # u1
    movq    %r9,  32(%rbp)      # v1
    movq    %r10, 40(%rbp)      # u2
    movq    %r11, 48(%rbp)      # v2
    movq    %r12, 56(%rbp)      # w
    movq    %r13, 64(%rbp)      # x
    movq    %r14, 72(%rbp)      # y
    movq    %r15, 80(%rbp)      # z
    movsd   %xmm0, 88(%rbp)     # alpha
    movsd   %xmm1, 96(%rbp)     # beta

    # Load pointers into registers we will use
    # We need:
    # %rax = n
    # %rbx = A
    # %rcx = u1
    # %rdx = v1
    # %rsi = u2
    # %r8  = v2
    # %r9  = w
    # %r10 = x
    # %r11 = y
    # %r12 = z
    # %xmm0 = alpha
    # %xmm1 = beta
    #
    # Loop variables:
    # %r13 = i
    # %r14 = j
    # %r15 = temp (row base)

    movq    8(%rbp), %rax       # n
    movq    16(%rbp), %rbx      # A
    movq    24(%rbp), %rcx      # u1
    movq    32(%rbp), %rdx      # v1
    movq    40(%rbp), %rsi      # u2
    movq    48(%rbp), %r8       # v2
    movq    56(%rbp), %r9       # w
    movq    64(%rbp), %r10      # x
    movq    72(%rbp), %r11      # y
    movq    80(%rbp), %r12      # z
    movsd   88(%rbp), %xmm0     # alpha
    movsd   96(%rbp), %xmm1     # beta

    # ============================================================
    # Step 1: A += outer(u1,v1) + outer(u2,v2)
    # ============================================================
    # for i = 0 to n-1:
    #   for j = 0 to n-1:
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]

    xorq    %r13, %r13          # i = 0

.L1_outer:
    # Load u1[i] and u2[i]
    movsd   (%rcx,%r13,8), %xmm2    # u1[i]
    movsd   (%rsi,%r13,8), %xmm3    # u2[i]

    # Compute base of row i in A: A + i*n*8
    # We need r15 = &A[i*n]
    # But we cannot use %rax as a scale factor.
    # So we compute: r15 = rbx + i*n*8
    # i*n*8 = (i*8)*n
    # Let's use:
    #   lea with scale 8 for i: r15 = i*8
    #   then multiply by n
    #   then add A

    # Actually, simpler:
    #   r15 = i * n
    #   r15 = r15 * 8
    #   r15 = r15 + A

    movq    %r13, %r15
    imulq   %rax, %r15          # r15 = i * n
    lea     (%rbx,%r15,8), %r15 # r15 = A + i*n*8

    xorq    %r14, %r14          # j = 0

.L1_inner:
    # Load v1[j] and v2[j]
    movsd   (%rdx,%r14,8), %xmm4    # v1[j]
    movsd   (%r8,%r14,8), %xmm5     # v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm2, %xmm4            # xmm4 = u1[i] * v1[j]
    mulsd   %xmm3, %xmm5            # xmm5 = u2[i] * v2[j]
    addsd   %xmm4, %xmm5            # xmm5 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n+j] += xmm5
    addsd   (%r15,%r14,8), %xmm5    # xmm5 += A[i*n+j]
    movsd   %xmm5, (%r15,%r14,8)    # store back

    incq    %r14
    cmpq    %rax, %r14
    jne     .L1_inner

    incq    %r13
    cmpq    %rax, %r13
    jne     .L1_outer

    # ============================================================
    # Step 2: x += beta * (A^T * y) + z
    # ============================================================
    # for i = 0 to n-1:
    #   sum = 0
    #   for j = 0 to n-1:
    #     sum += A[j*n+i] * y[j]
    #   x[i] += beta * sum + z[i]

    xorq    %r13, %r13          # i = 0

.L2_outer:
    # Compute t = A^T * y, component i: t = sum_{j=0}^{n-1} A[j*n+i] * y[j]
    pxor    %xmm2, %xmm2        # sum = 0

    xorq    %r14, %r14          # j = 0

.L2_inner:
    # A[j*n + i] is at A + j*n*8 + i*8
    # r15 = j*n*8
    movq    %r14, %r15
    imulq   %rax, %r15          # r15 = j * n
    lea     (%rbx,%r15,8), %r15 # r15 = A + j*n*8

    movsd   (%r15,%r13,8), %xmm3       # A[j*n+i]
    movsd   (%r11,%r14,8), %xmm4       # y[j]
    mulsd   %xmm3, %xmm4               # A[j*n+i] * y[j]
    addsd   %xmm4, %xmm2               # sum += ...

    incq    %r14
    cmpq    %rax, %r14
    jne     .L2_inner

    # Now xmm2 = t (the dot product)
    # x[i] += beta * t + z[i]
    mulsd   %xmm1, %xmm2            # beta * t
    movsd   (%r12,%r13,8), %xmm3    # z[i]
    addsd   %xmm3, %xmm2            # beta*t + z[i]
    addsd   (%r10,%r13,8), %xmm2    # += x[i]
    movsd   %xmm2, (%r10,%r13,8)    # store back to x[i]

    incq    %r13
    cmpq    %rax, %r13
    jne     .L2_outer

    # ============================================================
    # Step 3: w += alpha * (A * x)
    # Note: x has been updated in step 2
    # ============================================================
    # for i = 0 to n-1:
    #   sum = 0
    #   for j = 0 to n-1:
    #     sum += A[i*n+j] * x[j]
    #   w[i] += alpha * sum

    xorq    %r13, %r13          # i = 0

.L3_outer:
    # Compute (A*x)[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    pxor    %xmm2, %xmm2        # sum = 0

    # r15 = i*n*8
    movq    %r13, %r15
    imulq   %rax, %r15          # r15 = i * n
    lea     (%rbx,%r15,8), %r15 # r15 = A + i*n*8

    xorq    %r14, %r14          # j = 0

.L3_inner:
    movsd   (%r15,%r14,8), %xmm3    # A[i*n+j]
    movsd   (%r10,%r14,8), %xmm4    # x[j]
    mulsd   %xmm3, %xmm4            # A[i*n+j] * x[j]
    addsd   %xmm4, %xmm2            # sum += ...

    incq    %r14
    cmpq    %rax, %r14
    jne     .L3_inner

    # w[i] += alpha * sum
    mulsd   %xmm0, %xmm2            # alpha * sum
    addsd   (%r9,%r13,8), %xmm2     # += w[i]
    movsd   %xmm2, (%r9,%r13,8)     # store back

    incq    %r13
    cmpq    %rax, %r13
    jne     .L3_outer

    # ============================================================
    # Epilogue
    # ============================================================
    popq    %rdi
    popq    %rsi
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
