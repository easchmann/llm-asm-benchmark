    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments: x at [rsp+56], y at [rsp+64]
    movq    56(%rsp), %r14    # r14 = x
    movq    64(%rsp), %r15    # r15 = y

    # Base pointers
    movq    %rcx, %r12        # r12 = A base
    movq    %r8,  %r13        # r13 = B base

    # n
    movq    %rdi, %rbx        # rbx = n

    # Save alpha and beta
    movsd   %xmm0, %xmm6      # xmm6 = alpha
    movsd   %xmm1, %xmm7      # xmm7 = beta

    testq   %rbx, %rbx
    je      .Ldone

    # Outer loop: i from 0 to n-1
    xorl    %eax, %eax        # rax = 0

.Louter:
    # rax = i, rbx = n
    # Compute row offset in bytes: i * n * 8
    movq    %rax, %rcx
    imulq   %rbx, %rcx, %rcx  # rcx = i * n
    imulq   $8, %rcx, %rcx    # rcx = byte offset for row i

    # Row start pointers
    leaq    (%r12, %rcx), %rdi    # rdi = A + i*n*8 (start of row i in A)
    leaq    (%r13, %rcx), %rsi    # rsi = B + i*n*8 (start of row i in B)

    # Pointers for inner loop
    movq    %r14, %rdx             # rdx = x (start of vector x)

    # Accumulators for this row
    vzeroall                       # Zero all vector registers (simple, though slightly expensive)

    # ymm0 = accA, ymm1 = accB (both zero now)

    # Inner loop: j from 0 to n-1, process 4 at a time
    movq    %rbx, %rax             # rax = n (remaining elements)

.Linner_vec:
    cmpq    $4, %rax
    jl      .Linner_tail

    # Load 4 doubles
    vmovupd 0(%rdi), %ymm2         # ymm2 = A[i][j..j+3]
    vmovupd 0(%rsi), %ymm3         # ymm3 = B[i][j..j+3]
    vmovupd 0(%rdx), %ymm4         # ymm4 = x[j..j+3]

    # accA += vA * vx
    vmulpd  %ymm4, %ymm2, %ymm5    # ymm5 = vA * vx
    vaddpd  %ymm5, %ymm0, %ymm0    # ymm0 = accA

    # accB += vB * vx
    vmulpd  %ymm4, %ymm3, %ymm5    # ymm5 = vB * vx
    vaddpd  %ymm5, %ymm1, %ymm1    # ymm1 = accB

    # Advance
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rax

    jmp     .Linner_vec

.Linner_tail:
    # Scalar tail
    testq   %rax, %rax
    je      .Lreduce

    vxorpd  %xmm5, %xmm5, %xmm5    # tailA_acc = 0
    vxorpd  %xmm6, %xmm6, %xmm6    # Wait, xmm6 has alpha! 

    # I used xmm6 for alpha. Let me use xmm2 and xmm3 for tail accumulators.
    vxorpd  %xmm2, %xmm2, %xmm2    # tailA_acc = 0
    vxorpd  %xmm3, %xmm3, %xmm3    # tailB_acc = 0

.Linner_tail_loop:
    testq   %rax, %rax
    jle     .Lreduce

    movsd   0(%rdi), %xmm4         # A[i][j]
    movsd   0(%rsi), %xmm5         # B[i][j]
    movsd   0(%rdx), %xmm0         # x[j]  (using xmm0 temporarily)

    mulsd   %xmm0, %xmm4           # xmm4 = A[i][j] * x[j]
    mulsd   %xmm0, %xmm5           # xmm5 = B[i][j] * x[j]

    addsd   %xmm4, %xmm2           # tailA_acc += product
    addsd   %xmm5, %xmm3           # tailB_acc += product

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rax

    jmp     .Linner_tail_loop

.Lreduce:
    # Reduce ymm0 (accA) to scalar
    vextractf128 $0, %ymm0, %xmm4  # low 128: [d0, d1]
    vextractf128 $1, %ymm0, %xmm5  # high 128: [d2, d3]
    vaddpd   %xmm4, %xmm5, %xmm4   # [d0+d2, d1+d3]
    vshufpd  $0x1, %xmm4, %xmm4, %xmm4  # [d1+d3, d0+d2, d1+d3, d0+d2]
    vaddpd   %xmm4, %xmm4, %xmm4   # [sum, sum, sum, sum]
    # xmm4[0] = sA_vector

    # Reduce ymm1 (accB) to scalar
    vextractf128 $0, %ymm1, %xmm5  # low 128: [e0, e1]
    vextractf128 $1, %ymm1, %xmm0  # high 128: [e2, e3]
    vaddpd   %xmm5, %xmm0, %xmm5   # [e0+e2, e1+e3]
    vshufpd  $0x1, %xmm5, %xmm5, %xmm5  # [e1+e3, e0+e2, e1+e3, e0+e2]
    vaddpd   %xmm5, %xmm5, %xmm5   # [sum, sum, sum, sum]
    # xmm5[0] = sB_vector

    # Add tail accumulators (xmm2, xmm3)
    addsd    %xmm2, %xmm4           # sA = sA_vector + tailA
    addsd    %xmm3, %xmm5           # sB = sB_vector + tailB

    # y[i] = alpha * sA + beta * sB
    mulsd    %xmm6, %xmm4           # alpha * sA  (alpha in xmm6)
    mulsd    %xmm7, %xmm5           # beta * sB   (beta in xmm7)
    addsd    %xmm5, %xmm4           # result

    movsd    %xmm4, 0(%r15)        # store y[i]

    # Advance to next row
    addq     $8, %r15               # r15 += 8 (next y element)
    incq     %rax                   # rax = i+1

    cmpq     %rbx, %rax             # compare i+1 with n
    jb       .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
