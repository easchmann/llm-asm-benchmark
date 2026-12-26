    .text
    .globl  sort8
    .type   sort8, @function

// Macro: compare-exchange two 64-bit registers so that lo <= hi.
.macro SORT2 lo, hi
    movq \lo, %r12
    cmpq \hi, \lo
    cmovg \hi, \lo
    cmovg %r12, \hi
.endm

sort8:
    // Save callee-saved registers we use.
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    // r11 = pointer to array, r13 = number of 8-element groups.
    movq    %rsi, %r11
    movq    %rdi, %r13
    shrq    $3, %r13

.Lgroup_loop:
    // Load 8 elements of the current group.
    movq    0(%r11), %rax
    movq    8(%r11), %rbx
    movq    16(%r11), %rcx
    movq    24(%r11), %rdx
    movq    32(%r11), %rsi
    movq    40(%r11), %r8
    movq    48(%r11), %r9
    movq    56(%r11), %r10

    // Bubble sort network (28 adjacent compare-exchanges).
    // Pass 1
    SORT2   %rax, %rbx
    SORT2   %rbx, %rcx
    SORT2   %rcx, %rdx
    SORT2   %rdx, %rsi
    SORT2   %rsi, %r8
    SORT2   %r8, %r9
    SORT2   %r9, %r10

    // Pass 2
    SORT2   %rax, %rbx
    SORT2   %rbx, %rcx
    SORT2   %rcx, %rdx
    SORT2   %rdx, %rsi
    SORT2   %rsi, %r8
    SORT2   %r8, %r9

    // Pass 3
    SORT2   %rax, %rbx
    SORT2   %rbx, %rcx
    SORT2   %rcx, %rdx
    SORT2   %rdx, %rsi
    SORT2   %rsi, %r8

    // Pass 4
    SORT2   %rax, %rbx
    SORT2   %rbx, %rcx
    SORT2   %rcx, %rdx
    SORT2   %rdx, %rsi

    // Pass 5
    SORT2   %rax, %rbx
    SORT2   %rbx, %rcx
    SORT2   %rcx, %rdx

    // Pass 6
    SORT2   %rax, %rbx
    SORT2   %rbx, %rcx

    // Pass 7
    SORT2   %rax, %rbx

    // Store the sorted group back.
    movq    %rax, 0(%r11)
    movq    %rbx, 8(%r11)
    movq    %rcx, 16(%r11)
    movq    %rdx, 24(%r11)
    movq    %rsi, 32(%r11)
    movq    %r8, 40(%r11)
    movq    %r9, 48(%r11)
    movq    %r10, 56(%r11)

    // Advance to next group.
    addq    $64, %r11
    decq    %r13
    jnz     .Lgroup_loop

    // Restore callee-saved registers and return.
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   sort8, . - sort8
    .section .note.GNU-stack,"",@progbits
