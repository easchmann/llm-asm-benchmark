    .text
    .globl gemver
    .p2align 4

gemver:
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

    # System V calling convention:
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # r10 = w
    # r11 = x
    # r12 = y
    # r13 = z
    # xmm0 = alpha
    # xmm1 = beta

    # Save all parameters to stack
    movq    %rdi, -8(%rsp)     # n
    movq    %rsi, -16(%rsp)    # A
    movq    %rdx, -24(%rsp)    # u1
    movq    %rcx, -32(%rsp)    # v1
    movq    %r8,  -40(%rsp)    # u2
    movq    %r9,  -48(%rsp)    # v2
    movq    %r10, -56(%rsp)    # w
    movq    %r11, -64(%rsp)    # x
    movq    %r12, -72(%rsp)    # y
    movq    %r13, -80(%rsp)    # z

    # Check if n == 0
    testq   %rdi, %rdi
    je      .Ldone

    # Load pointers into callee-saved registers
    movq    -8(%rsp), %r15     # r15 = n
    movq    -16(%rsp), %r14    # r14 = A
    movq    -24(%rsp), %r13    # r13 = u1
    movq    -32(%rsp), %rbx    # rbx = v1
    movq    -40(%rsp), %r12    # r12 = u2
    movq    -48(%rsp), %r9     # r9 = v2
    movq    -56(%rsp), %r10    # r10 = w
    movq    -64(%rsp), %r11    # r11 = x
    movq    -72(%rsp), %r8     # r8 = y
    # z will be loaded from stack when needed (-80(%rsp))

    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorl    %ecx, %ecx         # i = 0
.Ls1_i:
    movsd   (%r13,%rcx,8), %xmm4   # u1[i]
    movsd   (%r12,%rcx,8), %xmm5   # u2[i]

    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %rax    # base of row i in A

    xorl    %edx, %edx             # j = 0
.Ls1_j:
    movsd   (%rbx,%rdx,8), %xmm6   # v1[j]
    movsd   (%r9,%rdx,8), %xmm7    # v2[j]
    mulsd   %xmm6, %xmm4           # u1[i] * v1[j]
    mulsd   %xmm7, %xmm5           # u2[i] * v2[j]
    addsd   %xmm5, %xmm4           # u1[i]*v1[j] + u2[i]*v2[j]
    addq    $0, %rdx               # noop to fix operand size issue - actually let's fix properly

    # Fix: use movsd to read A[i*n+j], add, then write back
    movsd   (%rax,%rdx,8), %xmm3
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rax,%rdx,8)

    incq    %rdx
    cmpq    %r15, %rdx
    jne     .Ls1_j

    incq    %rcx
    cmpq    %r15, %rcx
    jne     .Ls1_i

    # Step 2: x = x + beta * A^T * y + z
    xorl    %ecx, %ecx         # i = 0
.Ls2_i:
    # temp = 0
    xorps   %xmm6, %xmm6       # zero accumulator

    xorl    %edx, %edx             # j = 0
.Ls2_j:
    # A^T * y: result[i] = sum_j A[j*n + i] * y[j]
    movq    %rdx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %rax
    addq    %rcx, %rax             # &A[j*n + i]

    movsd   (%rax), %xmm7
    movsd   (%r8,%rdx,8), %xmm5    # y[j]
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6

    incq    %rdx
    cmpq    %r15, %rdx
    jne     .Ls2_j

    # x[i] = x[i] + beta * temp + z[i]
    mulsd   %xmm1, %xmm6           # beta * temp

    movsd   (%r11,%rcx,8), %xmm7   # x[i]
    addsd   %xmm6, %xmm7           # x[i] + beta * temp

    movq    -80(%rsp), %r13        # z pointer
    movsd   (%r13,%rcx,8), %xmm5   # z[i]
    addsd   %xmm5, %xmm7           # + z[i]

    movsd   %xmm7, (%r11,%rcx,8)   # store back

    incq    %rcx
    cmpq    %r15, %rcx
    jne     .Ls2_i

    # Step 3: w = w + alpha * A * x
    xorl    %ecx, %ecx         # i = 0
.Ls3_i:
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %rax    # base of row i in A

    xorps   %xmm6, %xmm6       # zero accumulator

    xorl    %edx, %edx             # j = 0
.Ls3_j:
    movsd   (%rax,%rdx,8), %xmm7   # A[i*n+j]
    movsd   (%r11,%rdx,8), %xmm5   # x[j]
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6

    incq    %rdx
    cmpq    %r15, %rdx
    jne     .Ls3_j

    # w[i] = w[i] + alpha * temp
    mulsd   %xmm0, %xmm6           # alpha * temp

    movsd   (%r10,%rcx,8), %xmm7   # w[i]
    addsd   %xmm6, %xmm7           # w[i] + alpha * temp
    movsd   %xmm7, (%r10,%rcx,8)   # store back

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
