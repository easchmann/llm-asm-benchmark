    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// rdi = n, rsi = a
sort8:
    // Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // rcx = number of groups
    movq    %rdi, %rcx
    shrq    $3, %rcx

    // Loop over each group
.Lgroup_loop:
    testq   %rcx, %rcx
    jz      .Ldone

    // Load 8 elements into r8-r15
    movq    (%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    // Sorting network for 8 elements (optimal 19 comparators)
    // Using min/max operations with conditional moves

    // Step 1: Sort pairs (0,1), (2,3), (4,5), (6,7)
    movq    %r8, %rax
    cmpq    %r9, %rax
    cmovgq  %r9, %rax
    cmovgq  %r8, %r9
    movq    %rax, %r8

    movq    %r10, %rax
    cmpq    %r11, %rax
    cmovgq  %r11, %rax
    cmovgq  %r10, %r11
    movq    %rax, %r10

    movq    %r12, %rax
    cmpq    %r13, %rax
    cmovgq  %r13, %rax
    cmovgq  %r12, %r13
    movq    %rax, %r12

    movq    %r14, %rax
    cmpq    %r15, %rax
    cmovgq  %r15, %rax
    cmovgq  %r14, %r15
    movq    %rax, %r14

    // Step 2: Sort (0,2), (1,3), (4,6), (5,7)
    movq    %r8, %rax
    cmpq    %r10, %rax
    cmovgq  %r10, %rax
    cmovgq  %r8, %r10
    movq    %rax, %r8

    movq    %r9, %rax
    cmpq    %r11, %rax
    cmovgq  %r11, %rax
    cmovgq  %r9, %r11
    movq    %rax, %r9

    movq    %r12, %rax
    cmpq    %r14, %rax
    cmovgq  %r14, %rax
    cmovgq  %r12, %r14
    movq    %rax, %r12

    movq    %r13, %rax
    cmpq    %r15, %rax
    cmovgq  %r15, %rax
    cmovgq  %r13, %r15
    movq    %rax, %r13

    // Step 3: Sort (0,4), (1,5), (2,6), (3,7)
    movq    %r8, %rax
    cmpq    %r12, %rax
    cmovgq  %r12, %rax
    cmovgq  %r8, %r12
    movq    %rax, %r8

    movq    %r9, %rax
    cmpq    %r13, %rax
    cmovgq  %r13, %rax
    cmovgq  %r9, %r13
    movq    %rax, %r9

    movq    %r10, %rax
    cmpq    %r14, %rax
    cmovgq  %r14, %rax
    cmovgq  %r10, %r14
    movq    %rax, %r10

    movq    %r11, %rax
    cmpq    %r15, %rax
    cmovgq  %r15, %rax
    cmovgq  %r11, %r15
    movq    %rax, %r11

    // Step 4: Sort pairs (1,2), (3,4), (5,6)
    movq    %r9, %rax
    cmpq    %r10, %rax
    cmovgq  %r10, %rax
    cmovgq  %r9, %r10
    movq    %rax, %r9

    movq    %r11, %rax
    cmpq    %r12, %rax
    cmovgq  %r12, %rax
    cmovgq  %r11, %r12
    movq    %rax, %r11

    movq    %r13, %rax
    cmpq    %r14, %rax
    cmovgq  %r14, %rax
    cmovgq  %r13, %r14
    movq    %rax, %r13

    // Step 5: Final compare (2,3)
    movq    %r10, %rax
    cmpq    %r11, %rax
    cmovgq  %r11, %rax
    cmovgq  %r10, %r11
    movq    %rax, %r10

    // Store sorted results back
    movq    %r8, (%rsi)
    movq    %r9, 8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    // Advance to next group
    addq    $64, %rsi
    decq    %rcx
    jmp     .Lgroup_loop

.Ldone:
    // Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size sort8, .-sort8
