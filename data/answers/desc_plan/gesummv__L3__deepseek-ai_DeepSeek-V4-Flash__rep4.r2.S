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
    movq    48(%rsp), %r14          # r14 = x (after 5 pushes + return addr)
    movq    56(%rsp), %r15          # r15 = y

    # Save alpha and beta in xmm registers
    movsd   %xmm0, %xmm8            # xmm8 = alpha
    movsd   %xmm1, %xmm9            # xmm9 = beta

    # Check for n == 0 (shouldn't happen per spec, but safe)
    testq   %rbx, %rbx
    jz      .Ldone

    # Compute k = n / 4 (number of vector iterations)
    movq    %rbx, %rax
    shrq    $2, %rax                # rax = n/4
    leaq    (%rax,%rax,4), %rcx     # rcx = 4*(n/4) = vector_limit
    movq    %rcx, %r11              # r11 = vector_limit (j stops here)

    # Initialize row index
    xorl    %edi, %edi              # edi = i (outer loop counter)

.Louter_loop:
    cmpq    %rbx, %rdi              # i >= n?
    jge     .Ldone

    # Compute row offsets in bytes
    movq    %rdi, %rax              # rax = i
    imulq   %rbx, %rax              # rax = i*n
    shlq    $3, %rax                # rax = i*n*8 (byte offset)

    # Set row pointers
    leaq    (%r12,%rax), %r8        # r8 = &A[i][0]
    leaq    (%r13,%rax), %r9        # r9 = &B[i][0]

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0.0 (A accumulator)
    vxorpd  %ymm1, %ymm1, %ymm1     # ymm1 = 0.0 (B accumulator)
    vxorpd  %xmm10, %xmm10, %xmm10  # xmm10 = scalar sumA
    vxorpd  %xmm11, %xmm11, %xmm11  # xmm11 = scalar sumB

    # Inner loop: process 4 elements at a time (j = 0 to vector_limit-1)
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
    # Horizontal sum of ymm0 (4 doubles)
    vhaddpd  %ymm0, %ymm0, %ymm0    # [a+b, c+d, a+b, c+d]
    vperm2f128 $1, %ymm0, %ymm0, %ymm2  # ymm2 = high 128 bits of ymm0
    vaddpd   %ymm2, %ymm0, %ymm0    # ymm0 = [sum, sum, sum, sum]
    # Extract scalar from ymm0[0] and add to xmm10
    vmovapd  %ymm0, %ymm7           # copy to scratch
    vmovsd   %xmm7, %xmm7, %xmm0    # xmm0 = low 64 bits of ymm7
    addsd    %xmm0, %xmm10          # xmm10 += vector sumA

    # Horizontal sum of ymm1 (4 doubles)
    vhaddpd  %ymm1, %ymm1, %ymm1    # [a+b, c+d, a+b, c+d]
    vperm2f128 $1, %ymm1, %ymm1, %ymm2  # ymm2 = high 128 bits of ymm1
    vaddpd   %ymm2, %ymm1, %ymm1    # ymm1 = [sum, sum, sum, sum]
    # Extract scalar from ymm1[0] and add to xmm11
    vmovapd  %ymm1, %ymm7           # copy to scratch
    vmovsd   %xmm7, %xmm7, %xmm1    # xmm1 = low 64 bits of ymm7
    addsd    %xmm1, %xmm11          # xmm11 += vector sumB

    # Compute tmp[i] = alpha * sumA
    movsd   %xmm10, %xmm2           # xmm2 = sumA
    mulsd   %xmm8, %xmm2            # xmm2 = alpha*sumA
    movsd   %xmm2, (%r10,%rdi,8)    # tmp[i] = ...

    # Compute y[i] = tmp[i] + beta * sumB
    movsd   %xmm11, %xmm3           # xmm3 = sumB
    mulsd   %xmm9, %xmm3            # xmm3 = beta*sumB
    addsd   %xmm2, %xmm3            # xmm3 = tmp[i] + beta*sumB
    movsd   %xmm3, (%r15,%rdi,8)    # y[i] = ...

    # Increment row counter and continue
    incq    %rdi                    # i++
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
