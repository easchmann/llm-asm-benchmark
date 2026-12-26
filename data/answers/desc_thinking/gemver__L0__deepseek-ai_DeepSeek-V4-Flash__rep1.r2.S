    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, 
#             const double *u1, const double *v1, const double *u2, const double *v2, 
#             double *w, double *x, const double *y, const double *z)
#
# SysV: rdi=n, rsi=alpha (low bits), rdx=beta (low bits), rcx=A, r8=u1, r9=v1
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
    
    # Save arguments
    movq    %rdi, -8(%rbp)          # n
    movsd   %xmm0, -16(%rbp)        # alpha
    movsd   %xmm1, -24(%rbp)        # beta
    movq    %rcx, -32(%rbp)         # A
    movq    %r8, -40(%rbp)          # u1
    movq    %r9, -48(%rbp)          # v1
    
    # Get stack arguments (after push, offsets are 16 bytes higher)
    movq    16(%rbp), %rax          # u2 (was at 8+8=16 relative to rbp)
    movq    %rax, -56(%rbp)
    movq    24(%rbp), %rax          # v2
    movq    %rax, -64(%rbp)
    movq    32(%rbp), %rax          # w
    movq    %rax, -72(%rbp)
    movq    40(%rbp), %rax          # x
    movq    %rax, -80(%rbp)
    movq    48(%rbp), %rax          # y
    movq    %rax, -88(%rbp)
    movq    56(%rbp), %rax          # z
    movq    %rax, -96(%rbp)
    
    movq    -8(%rbp), %r12          # n
    testq   %r12, %r12
    jle     .Ldone
    
    # Part 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %r13d, %r13d            # i = 0
.Louter1:
    movq    -40(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm0    # u1[i]
    movq    -56(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm1    # u2[i]
    
    imulq   %r12, %r13              # i*n
    xorl    %r14d, %r14d            # j = 0
.Linner1:
    movq    -32(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm2    # A[i*n+j]
    
    movq    -48(%rbp), %r15
    movsd   (%r15,%r14,8), %xmm3    # v1[j]
    mulsd   %xmm0, %xmm3            # u1[i]*v1[j]
    
    movq    -64(%rbp), %r15
    movsd   (%r15,%r14,8), %xmm4    # v2[j]
    mulsd   %xmm1, %xmm4            # u2[i]*v2[j]
    
    addsd   %xmm3, %xmm4
    addsd   %xmm2, %xmm4
    
    movsd   %xmm4, (%rax,%r13,8)    # store
    
    incq    %r13
    incq    %r14
    cmpq    %r12, %r14
    jl      .Linner1
    
    # Restore i (divide by n)
    movq    %r13, %rax
    xorl    %edx, %edx
    divq    %r12
    movq    %rax, %r13              # i = (i*n + n) / n = i+1
    cmpq    %r12, %r13
    jl      .Louter1
    
    # Part 2: x[i] += beta * A[j*n+i] * y[j]
    xorl    %r13d, %r13d            # i = 0
.Louter2:
    movsd   -24(%rbp), %xmm5        # beta
    movq    -80(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm6    # x[i]
    
    xorl    %ebx, %ebx              # j = 0
.Linner2:
    # Calculate index j*n+i
    movq    %r12, %rax
    imulq   %rbx, %rax
    addq    %r13, %rax
    
    movq    -32(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm7    # A[j*n+i]
    mulsd   %xmm5, %xmm7            # beta*A[j*n+i]
    
    movq    -88(%rbp), %rcx
    movsd   (%rcx,%rbx,8), %xmm8    # y[j]
    mulsd   %xmm8, %xmm7
    
    addsd   %xmm7, %xmm6
    
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Linner2
    
    movq    -80(%rbp), %rax
    movsd   %xmm6, (%rax,%r13,8)    # store x[i]
    incq    %r13
    cmpq    %r12, %r13
    jl      .Louter2
    
    # Part 3: x[i] += z[i]
    xorl    %r13d, %r13d
.Laddz:
    movq    -96(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm0    # z[i]
    movq    -80(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm1    # x[i]
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax,%r13,8)
    incq    %r13
    cmpq    %r12, %r13
    jl      .Laddz
    
    # Part 4: w[i] += alpha * A[i*n+j] * x[j]
    xorl    %r13d, %r13d            # i = 0
.Louter4:
    movsd   -16(%rbp), %xmm5        # alpha
    movq    -72(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm6    # w[i]
    
    imulq   %r12, %r13              # i*n
    xorl    %ebx, %ebx              # j = 0
.Linner4:
    movq    -32(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm7    # A[i*n+j]
    mulsd   %xmm5, %xmm7            # alpha*A[i*n+j]
    
    movq    -80(%rbp), %rcx
    movsd   (%rcx,%rbx,8), %xmm8    # x[j]
    mulsd   %xmm8, %xmm7
    
    addsd   %xmm7, %xmm6
    
    incq    %r13
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Linner4
    
    # Restore i and store w[i]
    movq    %r13, %rax
    xorl    %edx, %edx
    divq    %r12
    subq    $1, %rax                # (i*n + n)/n - 1 = i
    movq    %rax, %r13
    movq    -72(%rbp), %rcx
    movsd   %xmm6, (%rcx,%r13,8)    # store w[i]
    
    incq    %r13
    cmpq    %r12, %r13
    jl      .Louter4
    
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
