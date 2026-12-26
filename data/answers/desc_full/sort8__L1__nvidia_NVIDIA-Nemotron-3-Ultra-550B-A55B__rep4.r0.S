.text
.globl sort8
.type sort8, @function
sort8:
    # Save callee-saved registers we will use for the 8 elements
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = a
    movq    %rdi, %rdx          # %rdx = n
    movq    %rsi, %rcx          # %rcx = a (pointer)
    shrq    $3, %rdx            # %rdx = n/8 (number of groups)
    testq   %rdx, %rdx
    jz      .Ldone

.Lloop:
    # Load 8 elements (64 bytes) into registers r8-r15
    movq    (%rcx), %r8
    movq    8(%rcx), %r9
    movq    16(%rcx), %r10
    movq    24(%rcx), %r11
    movq    32(%rcx), %r12
    movq    40(%rcx), %r13
    movq    48(%rcx), %r14
    movq    56(%rcx), %r15

    # Sorting network for 8 elements (bitonic sort)
    # Macro for compare-swap: if reg1 > reg2 then swap
    .macro CSWAP reg1, reg2
        cmpq    \reg2, \reg1
        movq    \reg1, %rax
        cmovg   \reg2, \reg1
        cmovg   %rax, \reg2
    .endm

    # Stage 1: sort pairs
    CSWAP %r8, %r9
    CSWAP %r10, %r11
    CSWAP %r12, %r13
    CSWAP %r14, %r15

    # Stage 2: merge pairs into 4-element sorted sequences
    CSWAP %r8, %r10
    CSWAP %r9, %r11
    CSWAP %r12, %r14
    CSWAP %r13, %r15

    # Stage 3: inner swaps
    CSWAP %r9, %r10
    CSWAP %r13, %r14

    # Stage 4: merge the two 4-element sequences
    CSWAP %r8, %r12
    CSWAP %r9, %r13
    CSWAP %r10, %r14
    CSWAP %r11, %r15

    # Stage 5
    CSWAP %r10, %r12
    CSWAP %r11, %r13

    # Stage 6: final cleanup
    CSWAP %r9, %r10
    CSWAP %r11, %r12
    CSWAP %r13, %r14

    # Store the sorted 8 elements back to memory
    movq    %r8, (%rcx)
    movq    %r9, 8(%rcx)
    movq    %r10, 16(%rcx)
    movq    %r11, 24(%rcx)
    movq    %r12, 32(%rcx)
    movq    %r13, 40(%rcx)
    movq    %r14, 48(%rcx)
    movq    %r15, 56(%rcx)

    # Advance to next group
    addq    $64, %rcx
    decq    %rdx
    jnz     .Lloop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size sort8, .-sort8
