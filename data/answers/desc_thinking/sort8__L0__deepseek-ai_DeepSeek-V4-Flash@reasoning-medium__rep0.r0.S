    .text
    .globl sort8
    .type sort8, @function

    // Macro to perform a compare-and-exchange between two 64-bit registers.
    // If \a > \b, then \a = old \b (min) and \b = old \a (max).
    .macro SORT8_COMPARE a, b
    movq    \a, %rax
    movq    \b, %rdx
    cmpq    %rdx, %rax
    cmovgq  %rdx, \a
    cmovgq  %rax, \b
    .endm

sort8:
    // Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          // n
    movq    %rsi, %rbp          // a
    xorl    %edi, %edi          // g = 0

.Lloop:
    cmpq    %rbx, %rdi
    jge     .Lend

    // rcx = a + g * 8
    movq    %rdi, %rcx
    shlq    $3, %rcx
    addq    %rbp, %rcx

    // Load 8 elements from memory
    movq    0(%rcx), %r8
    movq    8(%rcx), %r9
    movq    16(%rcx), %r10
    movq    24(%rcx), %r11
    movq    32(%rcx), %r12
    movq    40(%rcx), %r13
    movq    48(%rcx), %r14
    movq    56(%rcx), %r15

    // The 19 compare-exchange operations of the sorting network
    SORT8_COMPARE %r8, %r9     // 0,1
    SORT8_COMPARE %r10, %r11   // 2,3
    SORT8_COMPARE %r12, %r13   // 4,5
    SORT8_COMPARE %r14, %r15   // 6,7
    SORT8_COMPARE %r8, %r10    // 0,2
    SORT8_COMPARE %r9, %r11    // 1,3
    SORT8_COMPARE %r12, %r14   // 4,6
    SORT8_COMPARE %r13, %r15   // 5,7
    SORT8_COMPARE %r9, %r10    // 1,2
    SORT8_COMPARE %r13, %r14   // 5,6
    SORT8_COMPARE %r8, %r12    // 0,4
    SORT8_COMPARE %r11, %r15   // 3,7
    SORT8_COMPARE %r9, %r13    // 1,5
    SORT8_COMPARE %r10, %r14   // 2,6
    SORT8_COMPARE %r9, %r12    // 1,4
    SORT8_COMPARE %r11, %r14   // 3,6
    SORT8_COMPARE %r10, %r12   // 2,4
    SORT8_COMPARE %r11, %r13   // 3,5
    SORT8_COMPARE %r11, %r12   // 3,4

    // Store the 8 sorted elements back
    movq    %r8, 0(%rcx)
    movq    %r9, 8(%rcx)
    movq    %r10, 16(%rcx)
    movq    %r11, 24(%rcx)
    movq    %r12, 32(%rcx)
    movq    %r13, 40(%rcx)
    movq    %r14, 48(%rcx)
    movq    %r15, 56(%rcx)

    addq    $8, %rdi
    jmp     .Lloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size sort8, .-sort8
