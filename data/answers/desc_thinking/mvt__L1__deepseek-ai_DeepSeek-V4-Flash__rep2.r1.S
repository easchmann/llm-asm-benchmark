    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    movq    %rdi, %r15          # r15 = n

    # ------------------------------------------------------------
    # Part 1: x1[i] += sum_j A[i*n + j] * y_1[j]
    xorl    %r12d, %r12d        # i = 0
.L1_outer:
    cmpq    %r12, %r15
    jge     .L1_inner
    jmp     .L1_done

.L1_inner:
    xorl    %r13d, %r13d        # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1 # scalar accumulator for tail

    # row_base = A + i*n
    movq    %r12, %rax
    imulq   %r15, %rax
    leaq    (%r9,%rax,8), %r10  # r10 = &A[i*n]

.L1_loop:
    cmpq    %r13, %r15
    jle     .L1_reduce

    # try to process 4 doubles at once
    movq    %r15, %r14
    subq    %r13, %r14
    cmpq    $4, %r14
    jl      .L1_scalar_tail

    vmovupd (%r10,%r13,8), %ymm2
    vmovupd (%rcx,%r13,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r13
    jmp     .L1_loop

.L1_scalar_tail:
    # scalar tail (at most 3 remaining)
    movsd   (%r10,%r13,8), %xmm2
    movsd   (%rcx,%r13,8), %xmm3
    mulsd   %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %r13
    cmpq    %r13, %r15
    jne     .L1_scalar_tail

.L1_reduce:
    # horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # add scalar tail in xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # x1[i] += result
    movsd   (%rsi,%r12,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r12,8)

    incq    %r12
    cmpq    %r12, %r15
    jne     .L1_outer
.L1_done:

    # ------------------------------------------------------------
    # Part 2: x2[i] += sum_j A[j*n + i] * y_2[j]
    xorl    %r12d, %r12d        # i = 0
.L2_outer:
    cmpq    %r12, %r15
    jge     .L2_inner
    jmp     .L2_done

.L2_inner:
    xorl    %r13d, %r13d        # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

.L2_loop:
    cmpq    %r13, %r15
    jle     .L2_reduce

    # scalar column access: A[j*n + i]
    movq    %r13, %rax
    imulq   %r15, %rax
    addq    %r12, %rax
    movsd   (%r9,%rax,8), %xmm2
    movsd   (%r8,%r13,8), %xmm3
    mulsd   %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %r13
    jmp     .L2_loop

.L2_reduce:
    # horizontal sum (only scalar tail used, but take the easy path)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0

    # x2[i] += result
    movsd   (%rdx,%r12,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r12,8)

    incq    %r12
    cmpq    %r12, %r15
    jne     .L2_outer
.L2_done:

    # epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mvt, .-mvt
