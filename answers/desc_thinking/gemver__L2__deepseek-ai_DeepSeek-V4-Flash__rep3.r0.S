    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#            const double *u1, const double *v1, const double *u2,
#            const double *v2, double *w, double *x,
#            const double *y, const double *z)
#
# Registers:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   stack: w (8), x (16), y (24), z (32)
#
# We will use:
#   r10 = n (preserved copy)
#   r11 = row index i
#   r12 = column index j
#   r13 = temporary pointer for A row
#   r14 = temporary pointer for vectors
#   r15 = loop bound (n*n)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # align stack (not strictly needed)

    movq    %rdi, %r10        # r10 = n
    testq   %r10, %r10
    jz      .Lend

    # Load vectors' base addresses from stack
    movq    16(%rbp), %r14    # w
    movq    24(%rbp), %r13    # x
    movq    32(%rbp), %r12    # y
    movq    40(%rbp), %r11    # z

    # ------------------------------------------------------------
    # Step 1:  A = A + u1*v1^T + u2*v2^T
    # Loop over i in [0, n)
    #   rowptr = A + i*n
    #   ui1 = u1[i], ui2 = u2[i]
    #   for j in [0, n):
    #       A[i*n+j] += ui1*v1[j] + ui2*v2[j]
    # ------------------------------------------------------------
    xorq    %r11, %r11        # i = 0
.Lloop1_i:
    cmpq    %r10, %r11
    jge     .Lstep2

    movq    %r11, %rax
    imulq   %r10, %rax
    leaq    (%rsi,%rax,8), %r13   # r13 = &A[i*n]

    movsd   (%rdx,%r11,8), %xmm2  # ui1
    movsd   (%r8,%r11,8), %xmm3   # ui2

    xorq    %r12, %r12       # j = 0
.Lloop1_j:
    cmpq    %r10, %r12
    jge     .Lnext1_i

    movsd   (%rcx,%r12,8), %xmm4  # v1[j]
    mulsd   %xmm2, %xmm4
    movsd   (%r9,%r12,8), %xmm5   # v2[j]
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4          # ui1*v1[j] + ui2*v2[j]

    movsd   (%r13,%r12,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r13,%r12,8)

    incq    %r12
    jmp     .Lloop1_j
.Lnext1_i:
    incq    %r11
    jmp     .Lloop1_i

    # ------------------------------------------------------------
    # Step 2:  x = x + beta*A^T*y + z
    # For i in [0, n):
    #   sum = 0
    #   for j in [0, n):
    #       sum += A[j*n + i] * y[j]   // A^T element (i,j) = A[j][i]
    #   x[i] += beta * sum + z[i]
    # ------------------------------------------------------------
.Lstep2:
    xorq    %r11, %r11       # i = 0
.Lloop2_i:
    cmpq    %r10, %r11
    jge     .Lstep3

    xorpd   %xmm6, %xmm6     # sum = 0.0
    xorq    %r12, %r12       # j = 0
.Lloop2_j:
    cmpq    %r10, %r12
    jge     .Ldone2_j

    # index = j*n + i
    movq    %r12, %rax
    imulq   %r10, %rax
    addq    %r11, %rax
    movsd   (%rsi,%rax,8), %xmm4   # A[j*n+i]
    movsd   (%r12,%r12,8), %xmm5   # y[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm6

    incq    %r12
    jmp     .Lloop2_j
.Ldone2_j:
    mulsd   %xmm1, %xmm6         # beta * sum
    movsd   (%r11,%r11,8), %xmm4 # z[i]
    addsd   %xmm4, %xmm6         # + z[i]
    movsd   (%r13,%r11,8), %xmm5 # x[i]
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r13,%r11,8) # store to x[i]

    incq    %r11
    jmp     .Lloop2_i

    # ------------------------------------------------------------
    # Step 3:  w = w + alpha*A*x
    # For i in [0, n):
    #   sum = 0
    #   for j in [0, n):
    #       sum += A[i*n + j] * x[j]
    #   w[i] += alpha * sum
    # ------------------------------------------------------------
.Lstep3:
    movq    16(%rbp), %r14    # reload w (may have been clobbered by previous loops)
    xorq    %r11, %r11       # i = 0
.Lloop3_i:
    cmpq    %r10, %r11
    jge     .Lend

    movq    %r11, %rax
    imulq   %r10, %rax
    leaq    (%rsi,%rax,8), %r15   # r15 = &A[i*n]

    xorpd   %xmm6, %xmm6     # sum = 0.0
    xorq    %r12, %r12       # j = 0
.Lloop3_j:
    cmpq    %r10, %r12
    jge     .Ldone3_j

    movsd   (%r15,%r12,8), %xmm4   # A[i*n+j]
    movsd   (%r13,%r12,8), %xmm5   # x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm6

    incq    %r12
    jmp     .Lloop3_j
.Ldone3_j:
    mulsd   %xmm0, %xmm6         # alpha * sum
    movsd   (%r14,%r11,8), %xmm4 # w[i]
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%r14,%r11,8)

    incq    %r11
    jmp     .Lloop3_i

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
