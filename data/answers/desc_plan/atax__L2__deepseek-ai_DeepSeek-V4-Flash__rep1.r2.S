    .text
    .globl atax

atax:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save m and n
    movq    %rdi, %rbp          # rbp = m
    movq    %rsi, %rbx          # rbx = n
    # rdx = A, rcx = x, r8 = y, r9 = tmp

    # Phase 1: tmp = A*x
    xorl    %r12d, %r12d        # i = 0
.Lp1_outer:
    cmpq    %rbp, %r12
    jge     .Lp2_start

    # accumulator in xmm0
    vxorpd  %xmm0, %xmm0, %xmm0

    # row pointer r14 = A + i*n*8
    movq    %rdx, %r14
    movq    %r12, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    addq    %rax, %r14

    # x pointer
    movq    %rcx, %r15
    xorl    %r13d, %r13d        # j = 0

.Lp1_inner:
    cmpq    %rbx, %r13
    jge     .Lp1_row_done

    # vectorize 4 at a time if possible
    leaq    4(%r13), %rax
    cmpq    %rbx, %rax
    jg      .Lp1_scalar

    vmovupd (%r14,%r13,8), %ymm1
    vmovupd (%r15,%r13,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r13
    jmp     .Lp1_inner

.Lp1_scalar:
    # process remaining scalars
.Lp1_scalar_loop:
    cmpq    %rbx, %r13
    jge     .Lp1_row_done

    vmovsd  (%r14,%r13,8), %xmm1
    vmovsd  (%r15,%r13,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r13
    jmp     .Lp1_scalar_loop

.Lp1_row_done:
    # store tmp[i]
    vmovsd  %xmm0, (%r9,%r12,8)
    incq    %r12
    jmp     .Lp1_outer

.Lp2_start:
    # Phase 2: y = A^T * tmp
    xorl    %r12d, %r12d        # j = 0
.Lp2_j_loop:
    cmpq    %rbx, %r12
    jge     .Ldone

    vxorpd  %xmm0, %xmm0, %xmm0

    # column pointer: A + j*8
    movq    %rdx, %r14
    movq    %r12, %rax
    shlq    $3, %rax
    addq    %rax, %r14

    # tmp pointer
    movq    %r9, %r15
    xorl    %r13d, %r13d        # i = 0

.Lp2_i_loop:
    cmpq    %rbp, %r13
    jge     .Lp2_store

    vmovsd  (%r14), %xmm1       # A[i*n + j]
    vmovsd  (%r15), %xmm2       # tmp[i]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    movq    %rbx, %rax
    shlq    $3, %rax
    addq    %rax, %r14
    addq    $8, %r15
    incq    %r13
    jmp     .Lp2_i_loop

.Lp2_store:
    vmovsd  %xmm0, (%r8,%r12,8)
    incq    %r12
    jmp     .Lp2_j_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
