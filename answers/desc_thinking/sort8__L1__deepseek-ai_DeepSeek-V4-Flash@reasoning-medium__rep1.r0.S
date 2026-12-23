    .text
    .globl  sort8
    .type   sort8, @function

sort8:
    # Save callee-saved registers that we will use.
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r11 = a (pointer to the array)
    movq    %rsi, %r11

    # r13 = number of groups = n / 8
    movq    %rdi, %r13
    shrq    $3, %r13           # divide by 8

.Lloop:
    # Load 8 elements from current group.
    movq    0(%r11), %rax      # element 0
    movq    8(%r11), %rbx      # element 1
    movq    16(%r11), %rcx     # element 2
    movq    24(%r11), %rdx     # element 3
    movq    32(%r11), %rsi     # element 4
    movq    40(%r11), %r8      # element 5
    movq    48(%r11), %r9      # element 6
    movq    56(%r11), %r10     # element 7

    # Sorting network for 8 elements (19 comparators).
    # Comparators are applied in order: (0,1), (2,3), (4,5), (6,7),
    # (0,2), (1,3), (4,6), (5,7), (1,2), (5,6), (0,4), (1,5),
    # (2,6), (3,7), (1,2), (3,6), (5,6), (2,3), (4,5)

    # (0,1): rax, rbx
    movq    %rax, %r12
    cmpq    %rbx, %rax
    cmovg   %rbx, %rax
    cmovg   %r12, %rbx

    # (2,3): rcx, rdx
    movq    %rcx, %r12
    cmpq    %rdx, %rcx
    cmovg   %rdx, %rcx
    cmovg   %r12, %rdx

    # (4,5): rsi, r8
    movq    %rsi, %r12
    cmpq    %r8, %rsi
    cmovg   %r8, %rsi
    cmovg   %r12, %r8

    # (6,7): r9, r10
    movq    %r9, %r12
    cmpq    %r10, %r9
    cmovg   %r10, %r9
    cmovg   %r12, %r10

    # (0,2): rax, rcx
    movq    %rax, %r12
    cmpq    %rcx, %rax
    cmovg   %rcx, %rax
    cmovg   %r12, %rcx

    # (1,3): rbx, rdx
    movq    %rbx, %r12
    cmpq    %rdx, %rbx
    cmovg   %rdx, %rbx
    cmovg   %r12, %rdx

    # (4,6): rsi, r9
    movq    %rsi, %r12
    cmpq    %r9, %rsi
    cmovg   %r9, %rsi
    cmovg   %r12, %r9

    # (5,7): r8, r10
    movq    %r8, %r12
    cmpq    %r10, %r8
    cmovg   %r10, %r8
    cmovg   %r12, %r10

    # (1,2): rbx, rcx
    movq    %rbx, %r12
    cmpq    %rcx, %rbx
    cmovg   %rcx, %rbx
    cmovg   %r12, %rcx

    # (5,6): r8, r9
    movq    %r8, %r12
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %r12, %r9

    # (0,4): rax, rsi
    movq    %rax, %r12
    cmpq    %rsi, %rax
    cmovg   %rsi, %rax
    cmovg   %r12, %rsi

    # (1,5): rbx, r8
    movq    %rbx, %r12
    cmpq    %r8, %rbx
    cmovg   %r8, %rbx
    cmovg   %r12, %r8

    # (2,6): rcx, r9
    movq    %rcx, %r12
    cmpq    %r9, %rcx
    cmovg   %r9, %rcx
    cmovg   %r12, %r9

    # (3,7): rdx, r10
    movq    %rdx, %r12
    cmpq    %r10, %rdx
    cmovg   %r10, %rdx
    cmovg   %r12, %r10

    # (1,2) again: rbx, rcx
    movq    %rbx, %r12
    cmpq    %rcx, %rbx
    cmovg   %rcx, %rbx
    cmovg   %r12, %rcx

    # (3,6): rdx, r9
    movq    %rdx, %r12
    cmpq    %r9, %rdx
    cmovg   %r9, %rdx
    cmovg   %r12, %r9

    # (5,6) again: r8, r9
    movq    %r8, %r12
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %r12, %r9

    # (2,3): rcx, rdx
    movq    %rcx, %r12
    cmpq    %rdx, %rcx
    cmovg   %rdx, %rcx
    cmovg   %r12, %rdx

    # (4,5): rsi, r8
    movq    %rsi, %r12
    cmpq    %r8, %rsi
    cmovg   %r8, %rsi
    cmovg   %r12, %r8

    # Store the sorted group back.
    movq    %rax, 0(%r11)
    movq    %rbx, 8(%r11)
    movq    %rcx, 16(%r11)
    movq    %rdx, 24(%r11)
    movq    %rsi, 32(%r11)
    movq    %r8, 40(%r11)
    movq    %r9, 48(%r11)
    movq    %r10, 56(%r11)

    # Advance pointer and loop counter.
    addq    $64, %r11
    decq    %r13
    jnz     .Lloop

    # Restore callee-saved registers.
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret
    .size   sort8, . - sort8

    .section .note.GNU-stack,"",@progbits
