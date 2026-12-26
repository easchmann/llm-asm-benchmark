    .text
    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8

    # Setup
    # %rdi = n, %rsi = a
    movq    %rdi, %r8       # r8 = n
    movq    %rsi, %rax      # rax = a
    shrq    $3, %r8         # r8 = n / 8

    # Loop
    testq   %r8, %r8
    jle     .Lsort8_end

.Lsort8_loop:
    # Load 8 elements into registers
    # v[0] -> %rbx
    # v[1] -> %r12
    # v[2] -> %r13
    # v[3] -> %r14
    # v[4] -> %r15
    # v[5] -> %rdx
    # v[6] -> %rdi
    # v[7] -> %rcx

    movq    (%rax), %rbx
    movq    8(%rax), %r12
    movq    16(%rax), %r13
    movq    24(%rax), %r14
    movq    32(%rax), %r15
    movq    40(%rax), %rdx
    movq    48(%rax), %rdi
    movq    56(%rax), %rcx

    # Comparator Network
    # Helper pattern:
    # movq %src, %xmm0
    # cmpq %src, %dst
    # cmovgq %dst, %src   # if src > dst, src = dst
    # cmovgq %xmm0, %dst  # if src > dst, dst = original src

    # 0: (0, 1) -> (rbx, r12)
    movq    %rbx, %xmm0
    cmpq    %rbx, %r12
    cmovgq  %r12, %rbx
    cmovgq  %xmm0, %r12

    # 1: (2, 3) -> (r13, r14)
    movq    %r13, %xmm0
    cmpq    %r13, %r14
    cmovgq  %r14, %r13
    cmovgq  %xmm0, %r14

    # 2: (4, 5) -> (r15, rdx)
    movq    %r15, %xmm0
    cmpq    %r15, %rdx
    cmovgq  %rdx, %r15
    cmovgq  %xmm0, %rdx

    # 3: (6, 7) -> (rdi, rcx)
    movq    %rdi, %xmm0
    cmpq    %rdi, %rcx
    cmovgq  %rcx, %rdi
    cmovgq  %xmm0, %rcx

    # 4: (0, 2) -> (rbx, r13)
    movq    %rbx, %xmm0
    cmpq    %rbx, %r13
    cmovgq  %r13, %rbx
    cmovgq  %xmm0, %r13

    # 5: (1, 3) -> (r12, r14)
    movq    %r12, %xmm0
    cmpq    %r12, %r14
    cmovgq  %r14, %r12
    cmovgq  %xmm0, %r14

    # 6: (4, 6) -> (r15, rdi)
    movq    %r15, %xmm0
    cmpq    %r15, %rdi
    cmovgq  %rdi, %r15
    cmovgq  %xmm0, %rdi

    # 7: (5, 7) -> (rdx, rcx)
    movq    %rdx, %xmm0
    cmpq    %rdx, %rcx
    cmovgq  %rcx, %rdx
    cmovgq  %xmm0, %rcx

    # 8: (1, 2) -> (r12, r13)
    movq    %r12, %xmm0
    cmpq    %r12, %r13
    cmovgq  %r13, %r12
    cmovgq  %xmm0, %r13

    # 9: (5, 6) -> (rdx, rdi)
    movq    %rdx, %xmm0
    cmpq    %rdx, %rdi
    cmovgq  %rdi, %rdx
    cmovgq  %xmm0, %rdi

    # 10: (0, 4) -> (rbx, r15)
    movq    %rbx, %xmm0
    cmpq    %rbx, %r15
    cmovgq  %r15, %rbx
    cmovgq  %xmm0, %r15

    # 11: (3, 7) -> (r14, rcx)
    movq    %r14, %xmm0
    cmpq    %r14, %rcx
    cmovgq  %rcx, %r14
    cmovgq  %xmm0, %rcx

    # 12: (1, 5) -> (r12, rdx)
    movq    %r12, %xmm0
    cmpq    %r12, %rdx
    cmovgq  %rdx, %r12
    cmovgq  %xmm0, %rdx

    # 13: (2, 6) -> (r13, rdi)
    movq    %r13, %xmm0
    cmpq    %r13, %rdi
    cmovgq  %rdi, %r13
    cmovgq  %xmm0, %rdi

    # 14: (1, 4) -> (r12, r15)
    movq    %r12, %xmm0
    cmpq    %r12, %r15
    cmovgq  %r15, %r12
    cmovgq  %xmm0, %r15

    # 15: (3, 6) -> (r14, rdi)
    movq    %r14, %xmm0
    cmpq    %r14, %rdi
    cmovgq  %rdi, %r14
    cmovgq  %xmm0, %rdi

    # 16: (2, 4) -> (r13, r15)
    movq    %r13, %xmm0
    cmpq    %r13, %r15
    cmovgq  %r15, %r13
    cmovgq  %xmm0, %r15

    # 17: (3, 5) -> (r14, rdx)
    movq    %r14, %xmm0
    cmpq    %r14, %rdx
    cmovgq  %rdx, %r14
    cmovgq  %xmm0, %rdx

    # 18: (3, 4) -> (r14, r15)
    movq    %r14, %xmm0
    cmpq    %r14, %r15
    cmovgq  %r15, %r14
    cmovgq  %xmm0, %r15

    # Store results back
    movq    %rbx, (%rax)
    movq    %r12, 8(%rax)
    movq    %r13, 16(%rax)
    movq    %r14, 24(%rax)
    movq    %r15, 32(%rax)
    movq    %rdx, 40(%rax)
    movq    %rdi, 48(%rax)
    movq    %rcx, 56(%rax)

    # Advance pointer and decrement counter
    addq    $64, %rax
    decq    %r8
    testq   %r8, %r8
    jne     .Lsort8_loop

.Lsort8_end:
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
