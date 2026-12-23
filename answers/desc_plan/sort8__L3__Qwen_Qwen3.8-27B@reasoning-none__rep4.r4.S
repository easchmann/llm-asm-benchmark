# x86-64 Linux, System V calling convention
# void sort8(long n, long *a)
# rdi = n, rsi = a
# Sorts each consecutive group of 8 64-bit signed integers in place.
# Uses scalar assembly with a sorting network.

    .text
    .globl sort8
    .p2align 4

sort8:
    # Save callee-saved registers we will use: rbx, r12, r13, r14
    # r15 will be used as a temporary scratch register, so we save it too.
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = pointer to current block

    # Number of 8-element groups
    shrq    $3, %rbx
    testq   %rbx, %rbx
    jz      .Ldone

    movq    %rbx, %rcx      # rcx = loop counter (caller-saved, no need to save)

.Lloop:
    # Load 8 elements into registers
    # rax = a[0]
    # rdx = a[1]
    # r8  = a[2]
    # r9  = a[3]
    # r10 = a[4]
    # r11 = a[5]
    # r13 = a[6]
    # r14 = a[7]
    # r15 = temporary for swaps

    movq    0(%r12),  %rax
    movq    8(%r12),  %rdx
    movq    16(%r12), %r8
    movq    24(%r12), %r9
    movq    32(%r12), %r10
    movq    40(%r12), %r11
    movq    48(%r12), %r13
    movq    56(%r12), %r14

    # Sorting Network for 8 elements (24 comparators)
    # Comparator pattern:
    #   cmpq  $reg_j, $reg_i   # Sets flags based on reg_i - reg_j
    #   cmovg $reg_i, %r15     # If reg_i > reg_j, r15 = reg_i
    #   cmovg $reg_j, $reg_i   # If reg_i > reg_j, reg_i = reg_j
    #   cmovg %r15, $reg_j     # If reg_i > reg_j, reg_j = r15 (original reg_i)
    
    # Define macro for comparator
    # Note: In GNU assembler, we can't easily use macros with register operands
    # unless we are careful. Let's just write them out.

    # Round 1: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rdx, %rax
    cmovg   %rax, %r15
    cmovg   %rdx, %rax
    cmovg   %r15, %rdx

    cmpq    %r9, %r8
    cmovg   %r8, %r15
    cmovg   %r9, %r8
    cmovg   %r15, %r9

    cmpq    %r11, %r10
    cmovg   %r10, %r15
    cmovg   %r11, %r10
    cmovg   %r15, %r11

    cmpq    %r14, %r13
    cmovg   %r13, %r15
    cmovg   %r14, %r13
    cmovg   %r15, %r14

    # Round 2: (0,2), (1,3), (4,6), (5,7)
    cmpq    %r8, %rax
    cmovg   %rax, %r15
    cmovg   %r8, %rax
    cmovg   %r15, %r8

    cmpq    %r9, %rdx
    cmovg   %rdx, %r15
    cmovg   %r9, %rdx
    cmovg   %r15, %r9

    cmpq    %r13, %r10
    cmovg   %r10, %r15
    cmovg   %r13, %r10
    cmovg   %r15, %r13

    cmpq    %r14, %r11
    cmovg   %r11, %r15
    cmovg   %r14, %r11
    cmovg   %r15, %r14

    # Round 3: (0,4), (1,5), (2,6), (3,7)
    cmpq    %r10, %rax
    cmovg   %rax, %r15
    cmovg   %r10, %rax
    cmovg   %r15, %r10

    cmpq    %r11, %rdx
    cmovg   %rdx, %r15
    cmovg   %r11, %rdx
    cmovg   %r15, %r11

    cmpq    %r13, %r8
    cmovg   %r8, %r15
    cmovg   %r13, %r8
    cmovg   %r15, %r13

    cmpq    %r14, %r9
    cmovg   %r9, %r15
    cmovg   %r14, %r9
    cmovg   %r15, %r14

    # Round 4: (1,3), (5,7)
    cmpq    %r9, %rdx
    cmovg   %rdx, %r15
    cmovg   %r9, %rdx
    cmovg   %r15, %r9

    cmpq    %r14, %r11
    cmovg   %r11, %r15
    cmovg   %r14, %r11
    cmovg   %r15, %r14

    # Round 5: (0,2), (4,6)
    cmpq    %r8, %rax
    cmovg   %rax, %r15
    cmovg   %r8, %rax
    cmovg   %r15, %r8

    cmpq    %r13, %r10
    cmovg   %r10, %r15
    cmovg   %r13, %r10
    cmovg   %r15, %r13

    # Round 6: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rdx, %rax
    cmovg   %rax, %r15
    cmovg   %rdx, %rax
    cmovg   %r15, %rdx

    cmpq    %r9, %r8
    cmovg   %r8, %r15
    cmovg   %r9, %r8
    cmovg   %r15, %r9

    cmpq    %r11, %r10
    cmovg   %r10, %r15
    cmovg   %r11, %r10
    cmovg   %r15, %r11

    cmpq    %r14, %r13
    cmovg   %r13, %r15
    cmovg   %r14, %r13
    cmovg   %r15, %r14

    # Round 7: (1,5), (3,7)
    cmpq    %r11, %rdx
    cmovg   %rdx, %r15
    cmovg   %r11, %rdx
    cmovg   %r15, %r11

    cmpq    %r14, %r9
    cmovg   %r9, %r15
    cmovg   %r14, %r9
    cmovg   %r15, %r14

    # Round 8: (1,3), (5,7)
    cmpq    %r9, %rdx
    cmovg   %rdx, %r15
    cmovg   %r9, %rdx
    cmovg   %r15, %r9

    cmpq    %r14, %r11
    cmovg   %r11, %r15
    cmovg   %r14, %r11
    cmovg   %r15, %r14

    # Store back to memory
    movq    %rax,  0(%r12)
    movq    %rdx,  8(%r12)
    movq    %r8,   16(%r12)
    movq    %r9,   24(%r12)
    movq    %r10,  32(%r12)
    movq    %r11,  40(%r12)
    movq    %r13,  48(%r12)
    movq    %r14,  56(%r12)

    # Next block
    addq    $64, %r12
    decq    %rcx
    jnz     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
