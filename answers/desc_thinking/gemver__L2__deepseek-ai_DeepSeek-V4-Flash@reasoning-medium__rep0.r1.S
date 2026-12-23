.text
.globl gemver
.type gemver, @function

gemver:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # Save alpha and beta
    movsd   %xmm0, (%rsp)
    movsd   %xmm1, 8(%rsp)

    # Move arguments to callee-saved / convenient registers
    movq    %rdi, %rbp          # n
    movq    %rsi, %r12          # A
    movq    %rdx, %r13          # u1
    movq    %rcx, %r14          # v1
    movq    %r8, %r15           # u2
    movq    %r9, %rbx           # v2

    # Step 1: A += u1*v1^T + u2*v2^T
    xorl    %edi, %edi          # i = 0
    testq   %rbp, %rbp
    jle     .Lstep2

.Louter1:
    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    (%r12,%rax,8), %rsi # row pointer A+i*n
    movsd   (%r13,%rdi,8), %xmm2  # u1[i]
    movsd   (%r15,%rdi,8), %xmm3  # u2[i]

    xorl    %ecx, %ecx          # j = 0
.Linner1:
    movsd   (%r14,%rcx,8), %xmm4  # v1[j]
    mulsd   %xmm2, %xmm4
    movsd   (%rbx,%rcx,8), %xmm5  # v2[j]
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4

    movsd   (%rsi,%rcx,8), %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rsi,%rcx,8)

    incq    %rcx
    cmpq    %rbp, %rcx
    jl      .Linner1

    incq    %rdi
    cmpq    %rbp, %rdi
    jl      .Louter1

.Lstep2:
    # Load needed pointers: x, y, z
    movq    96(%rsp), %r13      # x
    movq    104(%rsp), %r14     # y
    movq    112(%rsp), %r15     # z

    movsd   8(%rsp), %xmm1      # beta
    xorl    %ebx, %ebx          # i = 0
    testq   %rbp, %rbp
    jle     .Lstep3

.Louter2:
    xorpd   %xmm7, %xmm7        # sum = 0
    xorl    %edx, %edx          # j = 0
.Linner2:
    # A[j*n + i]
    movq    %rdx, %rax
    imulq   %rbp, %rax
    addq    %rbx, %rax
    movsd   (%r12,%rax,8), %xmm6
    mulsd   (%r14,%rdx,8), %xmm6 # * y[j]
    addsd   %xmm6, %xmm7

    incq    %rdx
    cmpq    %rbp, %rdx
    jl      .Linner2

    # x[i] = x[i] + beta*sum + z[i]
    mulsd   %xmm1, %xmm7        # beta * sum
    movsd   (%r13,%rbx,8), %xmm6
    addsd   %xmm7, %xmm6
    addsd   (%r15,%rbx,8), %xmm6 # + z[i]
    movsd   %xmm6, (%r13,%rbx,8)

    incq    %rbx
    cmpq    %rbp, %rbx
    jl      .Louter2

.Lstep3:
    # Load w pointer and alpha
    movq    88(%rsp), %r14      # w
    movsd   (%rsp), %xmm0       # alpha
    xorl    %ebx, %ebx          # i = 0
    testq   %rbp, %rbp
    jle     .Ldone

.Louter3:
    xorpd   %xmm7, %xmm7        # sum = 0
    movq    %rbx, %rax
    imulq   %rbp, %rax
    leaq    (%r12,%rax,8), %rsi # row pointer A+i*n
    xorl    %edx, %edx          # j = 0
.Linner3:
    movsd   (%rsi,%rdx,8), %xmm6
    mulsd   (%r13,%rdx,8), %xmm6 # * x[j]
    addsd   %xmm6, %xmm7

    incq    %rdx
    cmpq    %rbp, %rdx
    jl      .Linner3

    # w[i] = w[i] + alpha*sum
    mulsd   %xmm0, %xmm7        # alpha * sum
    movsd   (%r14,%rbx,8), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%r14,%rbx,8)

    incq    %rbx
    cmpq    %rbp, %rbx
    jl      .Louter3

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
