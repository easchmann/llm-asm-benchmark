    .text
    .globl mvt
    .type mvt, @function
    .size mvt, .-mvt

mvt:
    # System V: %rdi=n, %rsi=x1, %rdx=x2, %rcx=y_1, %r8=y_2, %r9=A
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx       # rbx = n
    movq %rsi, %r12       # r12 = x1
    movq %rdx, %r13       # r13 = x2
    movq %rcx, %r14       # r14 = y_1
    movq %r8,  %r15       # r15 = y_2
    movq %r9,  %rbp       # rbp = A

    # ========== Part 1: x1 += A * y_1 ==========
    testq %rbx, %rbx
    jle   .Lpart2

    xorl  %ecx, %ecx      # i = 0
.Lp1_loop:
    # rsi = &A[i*n]
    movq  %rbx, %rdx
    imulq %rcx, %rdx
    leaq  (%rbp, %rdx, 8), %rsi

    vpxor %ymm0, %ymm0, %ymm0   # accumulator = 0

    movq  %rsi, %rdi            # row pointer
    movq  %r14, %r8             # y_1 pointer

    # Vector inner loop (4 doubles at a time)
    movq  %rbx, %rax
    shrq  $2, %rax
    testq %rax, %rax
    je    .Lp1_tail

.Lp1_vec:
    vmovupd (%rdi), %ymm1
    vmovupd (%r8),  %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %r8
    decq    %rax
    jne     .Lp1_vec

.Lp1_tail:
    movq  %rbx, %rax
    andq  $3, %rax
    testq %rax, %rax
    je    .Lp1_store

.Lp1_tail_loop:
    movsd (%rdi), %xmm1
    movsd (%r8),  %xmm2
    mulsd %xmm2,  %xmm1
    addsd %xmm1,  %xmm0
    addq  $8, %rdi
    addq  $8, %r8
    decq  %rax
    jne   .Lp1_tail_loop

.Lp1_store:
    # Horizontal sum of ymm0 = [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = [c, d]
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = [a+c, b+d]
    movhlps %xmm0, %xmm1             # xmm1[0] = b+d
    addsd   %xmm1, %xmm0             # xmm0[0] = a+b+c+d

    # x1[i] += result
    leaq  (%r12, %rcx, 8), %rdi
    movsd (%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)

    incq  %rcx
    cmpq  %rbx, %rcx
    jne   .Lp1_loop

    # ========== Part 2: x2 += A^T * y_2 ==========
    # Reorganized for sequential A access:
    #   for j: for i: x2[i] += A[j*n+i] * y_2[j]
.Lpart2:
    testq %rbx, %rbx
    jle   .Ldone

    xorl  %ecx, %ecx      # j = 0
.Lp2_loop:
    # Broadcast y_2[j]
    movsd       (%r15, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # rsi = &A[j*n]
    movq  %rbx, %rdx
    imulq %rcx, %rdx
    leaq  (%rbp, %rdx, 8), %rsi

    movq  %r13, %r8       # x2 pointer

    # Vector over i (4 at a time)
    movq  %rbx, %rax
    shrq  $2, %rax
    testq %rax, %rax
    je    .Lp2_tail

.Lp2_vec:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r8),  %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    addq    $32, %rsi
    addq    $32, %r8
    decq    %rax
    jne     .Lp2_vec

.Lp2_tail:
    movq  %rbx, %rax
    andq  $3, %rax
    testq %rax, %rax
    je    .Lp2_next

.Lp2_tail_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm0,  %xmm1
    movsd (%r8),  %xmm2
    addsd %xmm1,  %xmm2
    movsd %xmm2, (%r8)
    addq  $8, %rsi
    addq  $8, %r8
    decq  %rax
    jne   .Lp2_tail_loop

.Lp2_next:
    incq  %rcx
    cmpq  %rbx, %rcx
    jne   .Lp2_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
