    .globl sort8
    .text
    .type sort8, @function
sort8:
    # Arguments: %rdi = n, %rsi = a
    # n is a positive multiple of 8
    # Sort each group of 8 consecutive long elements in place

    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rcx        # rcx = n (number of elements)
    movq %rsi, %rdx        # rdx = base pointer to array

    # We need to process n/8 groups
    shrq $3, %rcx          # rcx = n/8 = number of groups

    .L_loop:
        # Sort the 8 elements starting at %rdx
        # Load 8 longs into general purpose registers

        movq (%rdx), %r11      # r11 = a[0]
        movq 8(%rdx), %r10     # r10 = a[1]
        movq 16(%rdx), %r9     # r9 = a[2]
        movq 24(%rdx), %r8     # r8 = a[3]
        movq 32(%rdx), %r12    # r12 = a[4]
        movq 40(%rdx), %r13    # r13 = a[5]
        movq 48(%rdx), %r14    # r14 = a[6]
        movq 56(%rdx), %r15    # r15 = a[7]

        # Sorting network for 8 elements
        # Register mapping:
        # r11 = a[0], r10 = a[1], r9 = a[2], r8 = a[3]
        # r12 = a[4], r13 = a[5], r14 = a[6], r15 = a[7]

        # Use the optimal 19-comparator sorting network for 8 elements:
        #
        # (0,4), (1,5), (2,6), (3,7)
        # (0,2), (1,3), (4,6), (5,7)
        # (0,1), (2,3), (4,5), (6,7)
        # (1,4), (3,6)
        # (1,5), (3,7)
        # (2,4)
        # (4,5)
        # (2,6)
        # (4,6)
        # (3,5)

        # Helper: compare-swap(rA, rB) ensures rA <= rB
        # Pattern:
        #   movq rA, %rax
        #   cmpq rB, rA
        #   cmovgq rB, rA
        #   cmovgq %rax, rB

        # Stage 1: (0,4), (1,5), (2,6), (3,7)
        # cs(r11, r12): ensure r11 <= r12
        movq %r11, %rax
        cmpq %r12, %r11
        cmovgq %r12, %r11
        cmovgq %rax, %r12

        # cs(r10, r13): ensure r10 <= r13
        movq %r10, %rax
        cmpq %r13, %r10
        cmovgq %r13, %r10
        cmovgq %rax, %r13

        # cs(r9, r14): ensure r9 <= r14
        movq %r9, %rax
        cmpq %r14, %r9
        cmovgq %r14, %r9
        cmovgq %rax, %r14

        # cs(r8, r15): ensure r8 <= r15
        movq %r8, %rax
        cmpq %r15, %r8
        cmovgq %r15, %r8
        cmovgq %rax, %r15

        # Stage 2: (0,2), (1,3), (4,6), (5,7)
        # cs(r11, r9): ensure r11 <= r9
        movq %r11, %rax
        cmpq %r9, %r11
        cmovgq %r9, %r11
        cmovgq %rax, %r9

        # cs(r10, r8): ensure r10 <= r8
        movq %r10, %rax
        cmpq %r8, %r10
        cmovgq %r8, %r10
        cmovgq %rax, %r8

        # cs(r12, r14): ensure r12 <= r14
        movq %r12, %rax
        cmpq %r14, %r12
        cmovgq %r14, %r12
        cmovgq %rax, %r14

        # cs(r13, r15): ensure r13 <= r15
        movq %r13, %rax
        cmpq %r15, %r13
        cmovgq %r15, %r13
        cmovgq %rax, %r15

        # Stage 3: (0,1), (2,3), (4,5), (6,7)
        # cs(r11, r10): ensure r11 <= r10
        movq %r11, %rax
        cmpq %r10, %r11
        cmovgq %r10, %r11
        cmovgq %rax, %r10

        # cs(r9, r8): ensure r9 <= r8
        movq %r9, %rax
        cmpq %r8, %r9
        cmovgq %r8, %r9
        cmovgq %rax, %r8

        # cs(r12, r13): ensure r12 <= r13
        movq %r12, %rax
        cmpq %r13, %r12
        cmovgq %r13, %r12
        cmovgq %rax, %r13

        # cs(r14, r15): ensure r14 <= r15
        movq %r14, %rax
        cmpq %r15, %r14
        cmovgq %r15, %r14
        cmovgq %rax, %r15

        # Stage 4: (1,4), (3,6)
        # cs(r10, r12): ensure r10 <= r12
        movq %r10, %rax
        cmpq %r12, %r10
        cmovgq %r12, %r10
        cmovgq %rax, %r12

        # cs(r8, r14): ensure r8 <= r14
        movq %r8, %rax
        cmpq %r14, %r8
        cmovgq %r14, %r8
        cmovgq %rax, %r14

        # Stage 5: (1,5), (3,7)
        # cs(r10, r13): ensure r10 <= r13
        movq %r10, %rax
        cmpq %r13, %r10
        cmovgq %r13, %r10
        cmovgq %rax, %r13

        # cs(r8, r15): ensure r8 <= r15
        movq %r8, %rax
        cmpq %r15, %r8
        cmovgq %r15, %r8
        cmovgq %rax, %r15

        # Stage 6: (2,4)
        # cs(r9, r12): ensure r9 <= r12
        movq %r9, %rax
        cmpq %r12, %r9
        cmovgq %r12, %r9
        cmovgq %rax, %r12

        # Stage 7: (4,5)
        # cs(r12, r13): ensure r12 <= r13
        movq %r12, %rax
        cmpq %r13, %r12
        cmovgq %r13, %r12
        cmovgq %rax, %r13

        # Stage 8: (2,6)
        # cs(r9, r14): ensure r9 <= r14
        movq %r9, %rax
        cmpq %r14, %r9
        cmovgq %r14, %r9
        cmovgq %rax, %r14

        # Stage 9: (4,6)
        # cs(r12, r14): ensure r12 <= r14
        movq %r12, %rax
        cmpq %r14, %r12
        cmovgq %r14, %r12
        cmovgq %rax, %r14

        # Stage 10: (3,5)
        # cs(r8, r13): ensure r8 <= r13
        movq %r8, %rax
        cmpq %r13, %r8
        cmovgq %r13, %r8
        cmovgq %rax, %r13

        # Now the 8 elements should be sorted in registers:
        # r11 <= r10 <= r9 <= r8 <= r12 <= r13 <= r14 <= r15

        # Store them back in sorted order
        movq %r11, (%rdx)       # a[0]
        movq %r10, 8(%rdx)      # a[1]
        movq %r9, 16(%rdx)      # a[2]
        movq %r8, 24(%rdx)      # a[3]
        movq %r12, 32(%rdx)     # a[4]
        movq %r13, 40(%rdx)     # a[5]
        movq %r14, 48(%rdx)     # a[6]
        movq %r15, 56(%rdx)     # a[7]

        # Move to next group
        addq $64, %rdx          # 8 longs * 8 bytes = 64 bytes
        decq %rcx
        jnz .L_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

    .size sort8, .-sort8
