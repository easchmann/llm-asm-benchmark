    .globl sort8
    .text
    .type sort8, @function
sort8:
    # Arguments: %rdi = n, %rsi = a
    # n is a positive multiple of 8
    # Sort each group of 8 consecutive long elements in place

    pushq %rbp
    movq %rsp, %rbp

    movq %rdi, %rcx        # rcx = n (number of elements)
    movq %rsi, %rdx        # rdx = base pointer to array

    # We need to process n/8 groups
    shrq $3, %rcx          # rcx = n/8 = number of groups

    # r12 will be used as a temporary, but let's be careful
    # We'll use rax as the offset counter or just increment rdx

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

    # Sort these 8 values in ascending order
    # Sorting network for 8 elements with 19 compare-swaps

    # Stage 1: Compare-and-swap pairs
    # (0,1), (2,3), (4,5), (6,7)
    cmpq %r10, %r11
    cmovgq %r10, %r11
    cmpq %r11, %r10
    cmovgq %r11, %r10

    cmpq %r9, %r8
    cmovgq %r9, %r8
    cmpq %r8, %r9
    cmovgq %r8, %r9

    cmpq %r13, %r12
    cmovgq %r13, %r12
    cmpq %r12, %r13
    cmovgq %r12, %r13

    cmpq %r15, %r14
    cmovgq %r15, %r14
    cmpq %r14, %r15
    cmovgq %r14, %r15

    # Stage 2: Cross swaps
    # (0,2), (1,3), (4,6), (5,7)
    cmpq %r8, %r11
    cmovgq %r8, %r11
    cmpq %r11, %r8
    cmovgq %r11, %r8

    cmpq %r9, %r10
    cmovgq %r9, %r10
    cmpq %r10, %r9
    cmovgq %r10, %r9

    cmpq %r13, %r14
    cmovgq %r13, %r14
    cmpq %r14, %r13
    cmovgq %r14, %r13

    cmpq %r15, %r12
    cmovgq %r15, %r12
    cmpq %r12, %r15
    cmovgq %r12, %r15

    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    cmpq %r14, %r11
    cmovgq %r14, %r11
    cmpq %r11, %r14
    cmovgq %r11, %r14

    cmpq %r12, %r10
    cmovgq %r12, %r10
    cmpq %r10, %r12
    cmovgq %r10, %r12

    cmpq %r13, %r8
    cmovgq %r13, %r8
    cmpq %r8, %r13
    cmovgq %r8, %r13

    cmpq %r15, %r9
    cmovgq %r15, %r9
    cmpq %r9, %r15
    cmovgq %r9, %r15

    # Stage 4: (1,4), (3,6)
    cmpq %r12, %r10
    cmovgq %r12, %r10
    cmpq %r10, %r12
    cmovgq %r10, %r12

    cmpq %r13, %r9
    cmovgq %r13, %r9
    cmpq %r9, %r13
    cmovgq %r9, %r13

    # Stage 5: (2,4)
    cmpq %r14, %r8
    cmovgq %r14, %r8
    cmpq %r8, %r14
    cmovgq %r8, %r14

    # After the sorting network, the values in registers are sorted
    # Store them back
    movq %r11, (%rdx)
    movq %r10, 8(%rdx)
    movq %r8, 16(%rdx)
    movq %r9, 24(%rdx)
    movq %r14, 32(%rdx)
    movq %r12, 40(%rdx)
    movq %r13, 48(%rdx)
    movq %r15, 56(%rdx)

    # Move to next group
    addq $64, %rdx          # 8 longs * 8 bytes = 64 bytes
    decq %rcx
    jnz .L_loop

    popq %rbp
    ret

    .size sort8, .-sort8
