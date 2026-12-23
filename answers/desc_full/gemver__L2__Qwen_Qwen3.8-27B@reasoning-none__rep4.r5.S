    .text
    .globl gemver
    .p2align 4

gemver:
    # Save caller-saved registers that we will use
    # System V calling convention:
    # rdi = n
    # rsi = alpha (as double, but actually it's in xmm0)
    # Wait, let me re-read the signature carefully.
    # void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
    
    # Parameters:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # r10 = w
    # r11 = x
    # r12 = y
    # r13 = z

    # Let's save all the pointer parameters and n to the stack
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9

    # Save xmm0 (alpha) and xmm1 (beta) to stack since they're volatile
    # But we need them later. Let's save them in memory.
    
    # Store parameters to stack
    movq    %rdi, -8(%rsp)      # n
    movq    %rsi, -16(%rsp)     # A
    movq    %rdx, -24(%rsp)     # u1
    movq    %rcx, -32(%rsp)     # v1
    movq    %r8,  -40(%rsp)     # u2
    movq    %r9,  -48(%rsp)     # v2
    movq    %r10, -56(%rsp)     # w
    movq    %r11, -64(%rsp)     # x
    movq    %r12, -72(%rsp)     # y
    movq    %r13, -80(%rsp)     # z
    
    # Save alpha and beta
    movsd   %xmm0, -88(%rsp)    # alpha
    movsd   %xmm1, -96(%rsp)    # beta

    # Check if n == 0
    testq   %rdi, %rdi
    je      .Ldone

    # Load pointers into callee-saved registers for convenience
    movq    -8(%rsp), %r15      # r15 = n
    movq    -16(%rsp), %r14     # r14 = A
    movq    -24(%rsp), %r13     # r13 = u1
    movq    -32(%rsp), %r12     # r12 = v1
    movq    -40(%rsp), %rbx     # rbx = u2
    movq    -48(%rsp), %r11     # r11 = v2
    movq    -56(%rsp), %r10     # r10 = w
    movq    -64(%rsp), %r9      # r9 = x
    movq    -72(%rsp), %r8      # r8 = y
    # z is at -80(%rsp)

    # Step 1: A = A + u1*v1^T + u2*v2^T
    # For each i in [0, n):
    #   For each j in [0, n):
    #     A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]

    xorl    %ecx, %ecx          # i = 0
.Ls1_i:
    # i is in ecx, convert to 64-bit
    movq    %rcx, %rax
    imulq   %r15, %rax          # rax = i * n
    leaq    (%r14,%rax,8), %rax # rax = &A[i*n] (base of row i)

    # Load u1[i] and u2[i]
    movsd   (%r13,%rcx,8), %xmm4   # xmm4 = u1[i]
    movsd   (%rbx,%rcx,8), %xmm5   # xmm5 = u2[i]

    xorl    %edx, %edx              # j = 0
.Ls1_j:
    # Load v1[j] and v2[j]
    movsd   (%r12,%rdx,8), %xmm6   # xmm6 = v1[j]
    movsd   (%r11,%rdx,8), %xmm7   # xmm7 = v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    # Use temporary xmm0, xmm1
    movsd   %xmm4, %xmm0            # xmm0 = u1[i]
    mulsd   %xmm6, %xmm0            # xmm0 = u1[i]*v1[j]
    movsd   %xmm5, %xmm1            # xmm1 = u2[i]
    mulsd   %xmm7, %xmm1            # xmm1 = u2[i]*v2[j]
    addsd   %xmm1, %xmm0            # xmm0 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n + j] += xmm0
    movsd   (%rax,%rdx,8), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rax,%rdx,8)

    incq    %rdx
    cmpq    %r15, %rdx
    jne     .Ls1_j

    incq    %rcx
    cmpq    %r15, %rcx
    jne     .Ls1_i

    # Step 2: x = x + beta * A^T * y + z
    # For each i in [0, n):
    #   temp = 0
    #   For each j in [0, n):
    #     temp += A[j*n + i] * y[j]
    #   x[i] += beta * temp + z[i]

    movsd   -96(%rsp), %xmm1       # beta in xmm1

    xorl    %ecx, %ecx             # i = 0
.Ls2_i:
    # temp = 0
    xorps   %xmm6, %xmm6           # temp = 0

    xorl    %edx, %edx             # j = 0
.Ls2_j:
    # A^T[i][j] = A[j][i] = A[j*n + i]
    movq    %rdx, %rax
    imulq   %r15, %rax             # rax = j * n
    addq    %rcx, %rax             # rax = j * n + i
    leaq    (%r14,%rax,8), %rax    # rax = &A[j*n + i]

    movsd   (%rax), %xmm7          # xmm7 = A[j*n + i]
    movsd   (%r8,%rdx,8), %xmm5    # xmm5 = y[j]
    mulsd   %xmm5, %xmm7           # xmm7 = A[j*n + i] * y[j]
    addsd   %xmm7, %xmm6           # temp += xmm7

    incq    %rdx
    cmpq    %r15, %rdx
    jne     .Ls2_j

    # x[i] += beta * temp + z[i]
    # temp is in xmm6
    mulsd   %xmm1, %xmm6           # xmm6 = beta * temp

    movsd   (%r9,%rcx,8), %xmm7    # xmm7 = x[i]
    addsd   %xmm6, %xmm7           # xmm7 = x[i] + beta * temp

    movsd   -80(%rsp), %r13        # load z pointer (oops, r13 is u1)
    # Wait, I saved z to -80(%rsp), let me use that directly
    movsd   -80(%rsp), %r13        # This is wrong, -80(%rsp) is z pointer
    # Let me reload: the z pointer is stored at -80(%rsp)
    movq    -80(%rsp), %r13        # r13 = z pointer
    movsd   (%r13,%rcx,8), %xmm5   # xmm5 = z[i]
    addsd   %xmm5, %xmm7           # xmm7 = x[i] + beta * temp + z[i]

    movsd   %xmm7, (%r9,%rcx,8)    # store back to x[i]

    incq    %rcx
    cmpq    %r15, %rcx
    jne     .Ls2_i

    # Step 3: w = w + alpha * A * x
    # For each i in [0, n):
    #   temp = 0
    #   For each j in [0, n):
    #     temp += A[i*n + j] * x[j]
    #   w[i] += alpha * temp

    movsd   -88(%rsp), %xmm0       # alpha in xmm0

    xorl    %ecx, %ecx             # i = 0
.Ls3_i:
    movq    %rcx, %rax
    imulq   %r15, %rax             # rax = i * n
    leaq    (%r14,%rax,8), %rax    # rax = &A[i*n] (base of row i)

    # temp = 0
    xorps   %xmm6, %xmm6           # temp = 0

    xorl    %edx, %edx             # j = 0
.Ls3_j:
    movsd   (%rax,%rdx,8), %xmm7   # xmm7 = A[i*n + j]
    movsd   (%r9,%rdx,8), %xmm5    # xmm5 = x[j]
    mulsd   %xmm5, %xmm7           # xmm7 = A[i*n + j] * x[j]
    addsd   %xmm7, %xmm6           # temp += xmm7

    incq    %rdx
    cmpq    %r15, %rdx
    jne     .Ls3_j

    # w[i] += alpha * temp
    mulsd   %xmm0, %xmm6           # xmm6 = alpha * temp

    movsd   (%r10,%rcx,8), %xmm7   # xmm7 = w[i]
    addsd   %xmm6, %xmm7           # xmm7 = w[i] + alpha * temp
    movsd   %xmm7, (%r10,%rcx,8)   # store back to w[i]

    incq    %rcx
    cmpq    %r15, %rcx
    jne     .Ls3_i

.Ldone:
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
