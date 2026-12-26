    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %rbx              # rbx = n
    movq    %rcx, %r12              # r12 = A
    movq    %r8,  %r13              # r13 = B
    movq    %r9,  %r10              # r10 = tmp
    movq    48(%rsp), %r14          # r14 = x (after 5 pushes + ret addr = 40+8 = 48)
    movq    56(%rsp), %r15          # r15 = y

    # Save alpha and beta in xmm registers
    movsd   %xmm0, %xmm8            # xmm8 = alpha
    movsd   %xmm1, %xmm9            # xmm9 = beta

    # Check for n == 0
    testq   %rbx, %rbx
    jz      .Ldone

    # Compute vector_limit = 4 * (n/4)
    movq    %rbx, %rax
    shrq    $2, %rax                # rax = n/4
    leaq    (%rax,%rax,4), %rcx     # rcx = 4*(n/4) = vector_limit
    movq    %rcx, %r11              # r11 = vector_limit

    # Initialize row index
    xorl    %edi, %edi              # edi = i = 0

.Louter_loop:
    cmpq    %rbx, %rdi              # i >= n?
    jge     .Ldone

    # Compute row byte offset: i*n*8
    movq    %rdi, %rax
    imulq   %rbx, %rax              # rax = i*n
    shlq    $3, %rax                # rax = i*n*8

    # Set row pointers
    leaq    (%r12,%rax), %r8        # r8 = &A[i][0]
    leaq    (%r13,%rax), %r9        # r9 = &B[i][0]

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0 (A vector accumulator)
    vxorpd  %ymm1, %ymm1, %ymm1     # ymm1 = 0 (B vector accumulator)
    vxorpd  %xmm10, %xmm10, %xmm10  # xmm10 = 0 (A scalar accumulator)
    vxorpd  %xmm11, %xmm11, %xmm11  # xmm11 = 0 (B scalar accumulator)

    # Inner loop: process 4 elements at a time
    xorl    %ecx, %ecx              # ecx = j = 0
    cmpq    %r11, %rcx              # j < vector_limit?
    jge     .Lremainder

.Lvector_loop:
    # Load 4 x values
    vmovupd (%r14,%rcx,8), %ymm2    # ymm2 = x[j..j+3]
    # Load 4 A values
    vmovupd (%r8,%rcx,8), %ymm3     # ymm3 = A[i][j..j+3]
    # Load 4 B values
    vmovupd (%r9,%rcx,8), %ymm4     # ymm4 = B[i][j..j+3]

    # Multiply and accumulate
    vmulpd  %ymm3, %ymm2, %ymm5     # ymm5 = A*x
    vaddpd  %ymm5, %ymm0, %ymm0     # sumA += A*x
    vmulpd  %ymm4, %ymm2, %ymm6     # ymm6 = B*x
    vaddpd  %ymm6, %ymm1, %ymm1     # sumB += B*x

    addq    $4, %rcx                # j += 4
    cmpq    %r11, %rcx
    jl      .Lvector_loop

.Lremainder:
    # Handle remaining elements (j = vector_limit to n-1)
    cmpq    %rbx, %rcx              # j < n?
    jge     .Lreduce

.Lscalar_loop:
    # Load scalar values
    movsd   (%r14,%rcx,8), %xmm2    # xmm2 = x[j]
    movsd   (%r8,%rcx,8), %xmm3     # xmm3 = A[i][j]
    movsd   (%r9,%rcx,8), %xmm4     # xmm4 = B[i][j]

    # Accumulate scalars
    mulsd   %xmm2, %xmm3            # xmm3 = A[i][j]*x[j]
    addsd   %xmm3, %xmm10           # sumA += ...
    mulsd   %xmm2, %xmm4            # xmm4 = B[i][j]*x[j]
    addsd   %xmm4, %xmm11           # sumB += ...

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lscalar_loop

.Lreduce:
    # Horizontal sum of ymm0 (A accumulator)
    vperm2f128 $1, %ymm0, %ymm0, %ymm2   # ymm2 = high 128 bits of ymm0
    vaddpd  %ymm2, %ymm0, %ymm0          # ymm0 = [a0+a2, a1+a3, x, x]
    vperm2f128 $1, %ymm0, %ymm0, %ymm2   # get high half again
    vaddpd  %ymm2, %ymm0, %ymm0          # ymm0 = [sum, sum, sum, sum]
    # Extract low double from ymm0
    vmovq   %xmm0, %rax                  # rax = low 64 bits of ymm0
    movq    %rax, %xmm2                  # xmm2 = that value
    addsd   %xmm2, %xmm10                # xmm10 += vector sumA

    # Horizontal sum of ymm1 (B accumulator)
    vperm2f128 $1, %ymm1, %ymm1, %ymm2   # ymm2 = high 128 bits of ymm1
    vaddpd  %ymm2, %ymm1, %ymm1          # ymm1 = [b0+b2, b1+b3, x, x]
    vperm2f128 $1, %ymm1, %ymm1, %ymm2   # get high half again
    vaddpd  %ymm2, %ymm1, %ymm1          # ymm1 = [sum, sum, sum, sum]
    # Extract low double from ymm1
    vmovq   %xmm1, %rax                  # rax = low 64 bits of ymm1
    movq    %rax, %xmm3                  # xmm3 = that value
    addsd   %xmm3, %xmm11                # xmm11 += vector sumB

    # Compute tmp[i] = alpha * sumA
    movsd   %xmm10, %xmm2                # xmm2 = sumA
    mulsd   %xmm8, %xmm2                 # xmm2 = alpha*sumA
    movsd   %xmm2, (%r10,%rdi,8)         # tmp[i] = ...

    # Compute y[i] = tmp[i] + beta * sumB
    movsd   %xmm11, %xmm3                # xmm3 = sumB
    mulsd   %xmm9, %xmm3                 # xmm3 = beta*sumB
    addsd   %xmm2, %xmm3                 # xmm3 = tmp[i] + beta*sumB
    movsd   %xmm3, (%r15,%rdi,8)         # y[i] = ...

    # Increment row counter and continue
    incq    %rdi                         # i++
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
