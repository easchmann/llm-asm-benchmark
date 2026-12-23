# gemver - x86-64 System V, GNU assembler (AT&T syntax)
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Integer args: n=%rdi, A=%rsi, u1=%rdx, v1=%rcx, u2=%r8, v2=%r9
# Float args:   alpha=%xmm0, beta=%xmm1
# Stack args (at entry): w=8(%rsp), x=16(%rsp), y=24(%rsp), z=32(%rsp)

    .text
    .p2align 4
    .globl gemver
    .type   gemver, @function
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes (48 bytes): w=56(%rsp), x=64(%rsp), y=72(%rsp), z=80(%rsp)
    movq    %rdi, %r13             # %r13 = n
    movq    %rsi, %rbp             # %rbp = A
    movq    %rdx, %rbx             # %rbx = u1
    movq    %rcx, %r14             # %r14 = v1
    movq    %r8,  %r12             # %r12 = u2
    movq    %r9,  %r15             # %r15 = v2
    # alpha stays in %xmm0, beta in %xmm1 for the whole function.

# ----------------------------------------------------------------------
# Pass 1: A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
# Exact per-element order: (A + u1[i]*v1[j]) + u2[i]*v2[j]
# ----------------------------------------------------------------------
    xorl    %eax, %eax             # i = 0
.Lp1row:
    cmpq    %r13, %rax
    jge     .Lp1done
    movq    %rax, %rcx
    imulq   %r13, %rcx             # i*n
    leaq    (%rbp,%rcx,8), %rsi    # &A[i][0]
    vmovsd  (%rbx,%rax,8), %xmm2   # u1[i] (low lane)
    vmovsd  (%r12,%rax,8), %xmm3   # u2[i] (low lane)
    movq    %r14, %rdx             # &v1[0]
    movq    %r15, %rdi             # &v2[0]
    xorl    %ecx, %ecx             # j = 0
.Lp1elem:
    cmpq    %r13, %rcx
    jge     .Lp1nextrow
    vmovsd  (%rsi), %xmm4          # A[i][j]
    vmulsd  (%rdx), %xmm2, %xmm5   # u1[i]*v1[j]
    vaddsd  %xmm5, %xmm4, %xmm4    # A + u1*v1
    vmulsd  (%rdi), %xmm3, %xmm5   # u2[i]*v2[j]
    vaddsd  %xmm5, %xmm4, %xmm4    # (+ u2*v2)
    vmovsd  %xmm4, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rdi
    incq    %rcx
    jmp     .Lp1elem
.Lp1nextrow:
    incq    %rax
    jmp     .Lp1row
.Lp1done:

# ----------------------------------------------------------------------
# Pass 2: x[i] = x[i] + beta * A[j*n+i] * y[j],  j ascending (exact order)
# ----------------------------------------------------------------------
    movq    64(%rsp), %rbx         # %rbx = x
    movq    72(%rsp), %r14         # %r14 = y
    xorl    %eax, %eax             # i = 0
.Lp2i:
    cmpq    %r13, %rax
    jge     .Lp2done
    vmovsd  (%rbx,%rax,8), %xmm4   # running value of x[i]
    leaq    (%rbp,%rax,8), %rdx    # &A[0*n + i]  (row stride = 8*n)
    movq    %r14, %rdi             # &y[0]
    xorl    %r9d, %r9d             # j = 0
.Lp2elem:
    cmpq    %r13, %r9
    jge     .Lp2store
    vmulsd  (%rdx), %xmm1, %xmm5   # beta * A[j][i]
    vmulsd  (%rdi), %xmm5, %xmm5   # * y[j]
    vaddsd  %xmm5, %xmm4, %xmm4    # x[i] += term   (sequential in j)
    leaq    (%rdx,%r13,8), %rdx    # &A[(j+1)*n + i]
    addq    $8, %rdi
    incq    %r9
    jmp     .Lp2elem
.Lp2store:
    vmovsd  %xmm4, (%rbx,%rax,8)   # x[i] = result
    incq    %rax
    jmp     .Lp2i
.Lp2done:

# ----------------------------------------------------------------------
# Pass 3: x[i] = x[i] + z[i]
# ----------------------------------------------------------------------
    movq    %rbx, %rsi             # x
    movq    80(%rsp), %rdx         # z
    xorl    %eax, %eax
.Lp3elem:
    cmpq    %r13, %rax
    jge     .Lp3done
    vmovsd  (%rsi), %xmm4
    vaddsd  (%rdx), %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdx
    incq    %rax
    jmp     .Lp3elem
.Lp3done:

# ----------------------------------------------------------------------
# Pass 4: w[i] = w[i] + alpha * A[i*n+j] * x[j],  j ascending (exact order)
# ----------------------------------------------------------------------
    movq    56(%rsp), %rdx         # %rdx = w
    xorl    %eax, %eax             # i = 0
.Lp4i:
    cmpq    %r13, %rax
    jge     .Ldone
    vmovsd  (%rdx), %xmm6          # accumulator starts at w[i]
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%rbp,%rcx,8), %rsi    # &A[i][0]
    movq    %rbx, %rdi             # &x[0]
    xorl    %r9d, %r9d             # j = 0
.Lp4elem:
    cmpq    %r13, %r9
    jge     .Lp4store
    vmulsd  (%rsi), %xmm0, %xmm5   # alpha * A[i][j]
    vmulsd  (%rdi), %xmm5, %xmm5   # * x[j]
    vaddsd  %xmm5, %xmm6, %xmm6    # acc += term (strictly sequential)
    addq    $8, %rsi
    addq    $8, %rdi
    incq    %r9
    jmp     .Lp4elem
.Lp4store:
    vmovsd  %xmm6, (%rdx)          # w[i] = result
    addq    $8, %rdx
    incq    %rax
    jmp     .Lp4i

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
