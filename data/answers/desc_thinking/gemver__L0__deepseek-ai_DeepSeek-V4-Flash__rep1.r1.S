    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, 
#             const double *u1, const double *v1, const double *u2, const double *v2, 
#             double *w, double *x, const double *y, const double *z)
#
# SysV: rdi=n, rsi=alpha, rdx=beta, rcx=A, r8=u1, r9=v1
#       Stack: 8(%rsp)=u2, 16(%rsp)=v2, 24(%rsp)=w, 32(%rsp)=x
#              40(%rsp)=y, 48(%rsp)=z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp
    
    movq    %rdi, %r12              # n
    movsd   %xmm0, -8(%rbp)         # alpha
    movsd   %xmm1, -16(%rbp)        # beta
    movq    %rcx, -24(%rbp)         # A
    movq    %r8, -32(%rbp)          # u1
    movq    %r9, -40(%rbp)          # v1
    movq    16(%rbp), %rax
    movq    %rax, -48(%rbp)         # u2
    movq    24(%rbp), %rax
    movq    %rax, -56(%rbp)         # v2
    movq    32(%rbp), %rax
    movq    %rax, -64(%rbp)         # w
    movq    40(%rbp), %rax
    movq    %rax, -72(%rbp)         # x
    movq    48(%rbp), %rax
    movq    %rax, -80(%rbp)         # y
    movq    56(%rbp), %rax
    movq    %rax, -88(%rbp)         # z
    
    testq   %r12, %r12
    jle     .Ldone
    
    # Part 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %ebx, %ebx              # i = 0
.Louter1:
    movq    -32(%rbp), %rax
    movsd   (%rax,%rbx,8), %xmm0    # u1[i]
    movq    -48(%rbp), %rax
    movsd   (%rax,%rbx,8), %xmm1    # u2[i]
    
    imulq   %r12, %rbx              # i*n
    xorl    %r14d, %r14d            # j = 0
.Linner1:
    movq    -24(%rbp), %rax
    movsd   (%rax,%rbx,8), %xmm2    # A[i*n+j]
    
    movq    -40(%rbp), %r15
    movsd   (%r15,%r14,8), %xmm3    # v1[j]
    mulsd   %xmm0, %xmm3            # u1[i]*v1[j]
    
    movq    -56(%rbp), %r15
    movsd   (%r15,%r14,8), %xmm4    # v2[j]
    mulsd   %xmm1, %xmm4            # u2[i]*v2[j]
    
    addsd   %xmm3, %xmm4
    addsd   %xmm2, %xmm4
    
    movsd   %xmm4, (%rax,%rbx,8)    # store
    
    incq    %rbx
    incq    %r14
    cmpq    %r12, %r14
    jl      .Linner1
    
    decq    %rbx
    xorl    %r13d, %r13d
    movq    %r12, %rax
    testq   %r12, %r12
    jz      .Lskip1
.Ldivloop1:
    addq    %r12, %r13
    incq    %rax
    cmpq    %rbx, %r13
    jl      .Ldivloop1
.Lskip1:
    movq    %rax, %rbx              # i = i+1
    cmpq    %r12, %rbx
    jl      .Louter1
    
    # Part 2: x[i] += beta * A[j*n+i] * y[j]
    xorl    %r13d, %r13d            # i = 0
.Louter2:
    movsd   -16(%rbp), %xmm5        # beta
    movq    -72(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm6    # x[i]
    
    xorl    %ebx, %ebx              # j = 0
.Linner2:
    # Calculate index j*n+i
    movq    %r12, %rax
    imulq   %rbx, %rax
    addq    %r13, %rax
    
    movq    -24(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm7    # A[j*n+i]
    mulsd   %xmm5, %xmm7            # beta*A[j*n+i]
    
    movq    -80(%rbp), %rcx
    movsd   (%rcx,%rbx,8), %xmm8    # y[j]
    mulsd   %xmm8, %xmm7
    
    addsd   %xmm7, %xmm6
    
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Linner2
    
    movq    -72(%rbp), %rax
    movsd   %xmm6, (%rax,%r13,8)    # store x[i]
    incq    %r13
    cmpq    %r12, %r13
    jl      .Louter2
    
    # Part 3: x[i] += z[i]
    xorl    %r13d, %r13d
.Laddz:
    movq    -88(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm0    # z[i]
    movq    -72(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm1    # x[i]
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax,%r13,8)
    incq    %r13
    cmpq    %r12, %r13
    jl      .Laddz
    
    # Part 4: w[i] += alpha * A[i*n+j] * x[j]
    xorl    %r13d, %r13d            # i = 0
.Louter4:
    movsd   -8(%rbp), %xmm5         # alpha
    movq    -64(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm6    # w[i]
    
    imulq   %r12, %r13              # i*n
    xorl    %ebx, %ebx              # j = 0
.Linner4:
    movq    -24(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm7    # A[i*n+j]
    mulsd   %xmm5, %xmm7            # alpha*A[i*n+j]
    
    movq    -72(%rbp), %rcx
    movsd   (%rcx,%rbx,8), %xmm8    # x[j]
    mulsd   %xmm8, %xmm7
    
    addsd   %xmm7, %xmm6
    
    incq    %r13
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Linner4
    
    # Restore i index
    movq    %r13, %rax
    subq    %r12, %rax              # i*n + n - n = i*n
    movq    -64(%rbp), %rcx
    movsd   %xmm6, (%rcx,%rax,8)    # store w[i]
    
    # i = i+1
    movq    %r13, %rax
    xorl    %edx, %edx
    xorl    %r14d, %r14d
.Ldivloop4:
    addq    %r12, %r14
    incq    %rax
    cmpq    %r14, %r12
    jg      .Ldivloop4
    movq    %rax, %r13
    cmpq    %r12, %r13
    jl      .Louter4
    
.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
