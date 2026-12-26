    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, 
#             const double *u1, const double *v1, const double *u2, const double *v2, 
#             double *w, double *x, const double *y, const double *z)
#
# SysV: rdi=n, rsi=alpha, rdx=beta, rcx=A, r8=u1, r9=v1
#       8(%rbp)=u2, 16(%rbp)=v2, 24(%rbp)=w, 32(%rbp)=x
#       40(%rbp)=y, 48(%rbp)=z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp
    movq    %rdi, -8(%rbp)          # n
    movsd   %xmm0, -16(%rbp)        # alpha
    movsd   %xmm1, -24(%rbp)        # beta
    movq    %rcx, -32(%rbp)         # A
    movq    %r8, -40(%rbp)          # u1
    movq    %r9, -48(%rbp)          # v1
    movq    16(%rbp), %r10
    movq    %r10, -56(%rbp)         # u2
    movq    24(%rbp), %r10
    movq    %r10, -64(%rbp)         # v2
    movq    32(%rbp), %r10
    movq    %r10, -72(%rbp)         # w
    movq    40(%rbp), %r10
    movq    %r10, -80(%rbp)         # x
    movq    48(%rbp), %r10
    movq    %r10, -88(%rbp)         # y
    movq    56(%rbp), %r10
    movq    %r10, -96(%rbp)         # z
    
    # Save non-volatile registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Part 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq    -8(%rbp), %r12          # n
    testq   %r12, %r12
    jle     .Lpart2
    
    xorq    %r13, %r13              # i = 0
.Louter1:
    movq    -40(%rbp), %rax         # u1
    movsd   (%rax,%r13,8), %xmm0    # u1[i]
    movq    -56(%rbp), %rax         # u2
    movsd   (%rax,%r13,8), %xmm1    # u2[i]
    xorq    %r14, %r14              # j = 0
.Linner1:
    movq    -32(%rbp), %rax         # A
    imulq   %r12, %r13
    addq    %r14, %r13
    movsd   (%rax,%r13,8), %xmm2    # A[i*n+j]
    
    movq    -48(%rbp), %rax         # v1
    movsd   (%rax,%r14,8), %xmm3    # v1[j]
    mulsd   %xmm0, %xmm3            # u1[i]*v1[j]
    
    movq    -64(%rbp), %rax         # v2
    movsd   (%rax,%r14,8), %xmm4    # v2[j]
    mulsd   %xmm1, %xmm4            # u2[i]*v2[j]
    
    addsd   %xmm3, %xmm4            # u1*v1 + u2*v2
    addsd   %xmm2, %xmm4            # A + ...
    
    movq    -32(%rbp), %rax         
    movsd   %xmm4, (%rax,%r13,8)    # store back
    
    subq    %r14, %r13              # undo index offset
    incq    %r14
    cmpq    %r12, %r14
    jl      .Linner1
    addq    %r14, %r13              # fix for next iteration
    decq    %r13                     # i was added - restore
    movq    %r12, %rax
    imulq   %r12, %rax
    subq    %rax, %r13              # correct i*n back
    incq    %r13                     # i++
    cmpq    %r12, %r13
    jl      .Louter1
    
.Lpart2:
    # Part 2: x[i] += beta * A[j*n+i] * y[j]
    xorq    %r13, %r13              # i = 0
.Louter2:
    movsd   -24(%rbp), %xmm5        # beta
    movq    -80(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm6    # x[i]
    xorq    %r14, %r14              # j = 0
.Linner2:
    # A[j*n + i]
    movq    -32(%rbp), %rax
    imulq   %r12, %r14
    addq    %r13, %r14
    movsd   (%rax,%r14,8), %xmm7    # A[j*n+i]
    mulsd   %xmm5, %xmm7            # beta * A
    
    movq    -88(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm8    # y[j]
    mulsd   %xmm8, %xmm7            # beta*A*y[j]
    addsd   %xmm7, %xmm6            # x[i] += ...
    
    subq    %r13, %r14              # undo
    movq    %r12, %rax
    xorq    %rdx, %rdx
    divq    %r12
    incq    %r14
    cmpq    %r12, %r14
    jl      .Linner2
    
    movq    -80(%rbp), %rax
    movsd   %xmm6, (%rax,%r13,8)    # store x[i]
    incq    %r13
    cmpq    %r12, %r13
    jl      .Louter2
    
    # Part 3: x[i] += z[i]
    xorq    %r13, %r13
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
    xorq    %r13, %r13              # i = 0
.Louter4:
    movsd   -16(%rbp), %xmm5        # alpha
    movq    -72(%rbp), %rax
    movsd   (%rax,%r13,8), %xmm6    # w[i]
    xorq    %r14, %r14              # j = 0
.Linner4:
    # A[i*n + j]
    movq    -32(%rbp), %rax
    imulq   %r12, %r13
    addq    %r14, %r13
    movsd   (%rax,%r13,8), %xmm7    # A[i*n+j]
    mulsd   %xmm5, %xmm7            # alpha*A
    
    movq    -80(%rbp), %rax
    movsd   (%rax,%r14,8), %xmm8    # x[j]
    mulsd   %xmm8, %xmm7            # alpha*A*x[j]
    addsd   %xmm7, %xmm6            # w[i] += ...
    
    subq    %r14, %r13              # undo index
    imulq   %r12, %rax              # dummy to avoid clobbering
    movq    %r12, %rax
    xorq    %rdx, %rdx
    divq    %r12
    incq    %r14
    cmpq    %r12, %r14
    jl      .Linner4
    
    movq    -72(%rbp), %rax
    movsd   %xmm6, (%rax,%r13,8)    # store w[i]
    movq    %r12, %rax
    imulq   %r12, %rax
    subq    %rax, %r13              # reset i*n
    incq    %r13
    cmpq    %r12, %r13
    jl      .Louter4
    
    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    ret
    .size gemver, .-gemver
