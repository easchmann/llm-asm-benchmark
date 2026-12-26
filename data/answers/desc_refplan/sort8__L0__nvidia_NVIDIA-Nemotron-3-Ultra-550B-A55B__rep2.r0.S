# x86-64 assembly implementation of sort8
# Sorts an array of 64-bit integers in place, 8 elements at a time,
# using a fixed sorting network of 19 compare-exchange steps.
# System V AMD64 ABI, GNU assembler (AT&T syntax).

.section .text
.globl sort8
.type sort8, @function

sort8:
    # Prologue: save callee-saved registers used as element storage / temp
    pushq   %rbp
    pushq   %rbx

    # rdi = n (number of elements), rsi = a (pointer to array)
    # Number of groups = n / 8. n is a positive multiple of 8.
    shrq    $3, %rdi            # rdi = group count
    testq   %rdi, %rdi
    jz      .Lreturn            # Should not happen per spec, but safe

.Lgroup_loop:
    # Load 8 elements (0..7) into registers:
    # rax, rcx, rdx, r8, r9, r10, r11, rbx
    movq    (%rsi), %rax
    movq    8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %rbx

    # Sorting network: 19 compare-exchange steps.
    # Each step: compare reg_lo (p) with reg_hi (q) as signed.
    # If reg_lo > reg_hi, swap them using cmovg and a temporary (rbp).

    # Step 0: {0, 1} -> rax, rcx
    movq    %rax, %rbp
    cmpq    %rcx, %rax
    cmovg   %rcx, %rax
    cmovg   %rbp, %rcx

    # Step 1: {2, 3} -> rdx, r8
    movq    %rdx, %rbp
    cmpq    %r8, %rdx
    cmovg   %r8, %rdx
    cmovg   %rbp, %r8

    # Step 2: {4, 5} -> r9, r10
    movq    %r9, %rbp
    cmpq    %r10, %r9
    cmovg   %r10, %r9
    cmovg   %rbp, %r10

    # Step 3: {6, 7} -> r11, rbx
    movq    %r11, %rbp
    cmpq    %rbx, %r11
    cmovg   %rbx, %r11
    cmovg   %rbp, %rbx

    # Step 4: {0, 2} -> rax, rdx
    movq    %rax, %rbp
    cmpq    %rdx, %rax
    cmovg   %rdx, %rax
    cmovg   %rbp, %rdx

    # Step 5: {1, 3} -> rcx, r8
    movq    %rcx, %rbp
    cmpq    %r8, %rcx
    cmovg   %r8, %rcx
    cmovg   %rbp, %r8

    # Step 6: {4, 6} -> r9, r11
    movq    %r9, %rbp
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %rbp, %r11

    # Step 7: {5, 7} -> r10, rbx
    movq    %r10, %rbp
    cmpq    %rbx, %r10
    cmovg   %rbx, %r10
    cmovg   %rbp, %rbx

    # Step 8: {1, 2} -> rcx, rdx
    movq    %rcx, %rbp
    cmpq    %rdx, %rcx
    cmovg   %rdx, %rcx
    cmovg   %rbp, %rdx

    # Step 9: {5, 6} -> r10, r11
    movq    %r10, %rbp
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rbp, %r11

    # Step 10: {0, 4} -> rax, r9
    movq    %rax, %rbp
    cmpq    %r9, %rax
    cmovg   %r9, %rax
    cmovg   %rbp, %r9

    # Step 11: {3, 7} -> r8, rbx
    movq    %r8, %rbp
    cmpq    %rbx, %r8
    cmovg   %rbx, %r8
    cmovg   %rbp, %rbx

    # Step 12: {1, 5} -> rcx, r10
    movq    %rcx, %rbp
    cmpq    %r10, %rcx
    cmovg   %r10, %rcx
    cmovg   %rbp, %r10

    # Step 13: {2, 6} -> rdx, r11
    movq    %rdx, %rbp
    cmpq    %r11, %rdx
    cmovg   %r11, %rdx
    cmovg   %rbp, %r11

    # Step 14: {1, 4} -> rcx, r9
    movq    %rcx, %rbp
    cmpq    %r9, %rcx
    cmovg   %r9, %rcx
    cmovg   %rbp, %r9

    # Step 15: {3, 6} -> r8, r11
    movq    %r8, %rbp
    cmpq    %r11, %r8
    cmovg   %r11, %r8
    cmovg   %rbp, %r11

    # Step 16: {2, 4} -> rdx, r9
    movq    %rdx, %rbp
    cmpq    %r9, %rdx
    cmovg   %r9, %rdx
    cmovg   %rbp, %r9

    # Step 17: {3, 5} -> r8, r10
    movq    %r8, %rbp
    cmpq    %r10, %r8
    cmovg   %r10, %r8
    cmovg   %rbp, %r10

    # Step 18: {3, 4} -> r8, r9
    movq    %r8, %rbp
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %rbp, %r9

    # Store sorted elements back to memory
    movq    %rax, (%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8, 24(%rsi)
    movq    %r9, 32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    # Advance to next group
    addq    $64, %rsi           # 8 elements * 8 bytes
    decq    %rdi
    jnz     .Lgroup_loop

.Lreturn:
    # Epilogue
    popq    %rbx
    popq    %rbp
    ret

.size sort8, .-sort8
