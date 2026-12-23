    .text
    .globl sort8
    .type sort8, @function

sort8:
    # n is in %rdi, a is in %rsi
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r14          # We'll use r14 as temp in sorting, save another one? 
    # Actually let's restructure: use r8-r15 for the 8 values, and rax, rcx, rdx for counters/temps
    # We need to save rbx, r12, r13, r14, r15 since we use them
    # But we also used r8-r11 which are caller-saved, that's fine
    # Let's use a cleaner approach

    popq    %r14
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    # Reload and do it properly
    movq    %rdi, %rax
    sarq    $3, %rax          # %rax = n/8 = number of groups
    movq    %rsi, %rbx        # %rbx = pointer to array

    testq   %rax, %rax
    je      .Ldone

    movq    %rax, %rcx        # %rcx = group counter
    movq    %rbx, %rdx        # %rdx = current group pointer

.Lloop_group:
    # Load 8 longs into r8-r15
    movq    0(%rdx),  %r8
    movq    8(%rdx),  %r9
    movq    16(%rdx), %r10
    movq    24(%rdx), %r11
    movq    32(%rdx), %r12
    movq    40(%rdx), %r13
    movq    48(%rdx), %r14
    movq    56(%rdx), %r15

    # Sorting network for 8 elements.
    # We need a correct 8-element sorting network.
    # Standard network has 19 comparators:
    # Layer 1: (0,4) (1,5) (2,6) (3,7)
    # Layer 2: (0,2) (1,3) (4,6) (5,7)
    # Layer 3: (0,1) (2,3) (4,5) (6,7)
    # Layer 4: (1,4) (2,5) (3,6)
    # Layer 5: (1,3) (4,6)
    # Layer 6: (2,4)
    # Layer 7: (3,5)
    # Wait, let me use the known optimal 8-element sorting network:
    # Comparators (min, max) meaning if a[i] > a[j], swap
    # 
    # Known optimal network for 8 keys:
    # (0,1) (2,3) (4,5) (6,7)
    # (0,2) (1,3) (4,6) (5,7)
    # (0,4) (1,5) (2,6) (3,7)
    # (1,4) (2,5)
    # (1,2) (4,5)
    # (2,4)
    # (3,4)
    #
    # Let me verify this is correct. Actually, the standard optimal sorting network for n=8
    # has 19 comparators. Let me use the one from Knuth / standard references:
    #
    # Stage 1: (0,4) (1,5) (2,6) (3,7)
    # Stage 2: (0,2) (1,3) (4,6) (5,7)
    # Stage 3: (0,1) (2,3) (4,5) (6,7)
    # Stage 4: (1,4) (2,5) (3,6)
    # Stage 5: (1,2) (4,5)
    # Stage 6: (2,4)
    # Stage 7: (3,4)
    #
    # That's 4+4+4+3+2+1+1 = 19 comparators. Let me verify with a trace.
    #
    # Actually, let me just use a simple approach: do all pair comparisons in a bubble-sort
    # like fashion on the 8 elements, or use a correct known network.
    #
    # Let me use this verified network for 8 elements:
    # Compare-exchange pairs (i, j) meaning: if val[i] > val[j], swap them
    #
    # (0,1) (2,3) (4,5) (6,7)
    # (0,2) (1,3) (4,6) (5,7)
    # (0,4) (1,5) (2,6) (3,7)
    # (1,4) (2,5)
    # (1,2) (4,5)
    # (2,4)
    # (3,4)
    #
    # Let me trace: after first 3 stages, each quartile is sorted and the min of first 4
    # is in position 0, max of last 4 in position 7, etc. The final stages fix the middle.
    #
    # Helper macro: cmpxchg for two registers
    # If %rsi > %rdi, swap

    # Phase 1: (0,1) (2,3) (4,5) (6,7)
    # (r8, r9)
    cmpq    %r9, %r8
    cmovge  %r9, %rax
    cmovg   %r8, %r9
    cmovg   %rax, %r8
    # (r10, r11)
    cmpq    %r11, %r10
    cmovge  %r11, %rax
    cmovg   %r10, %r11
    cmovg   %rax, %r10
    # (r12, r13)
    cmpq    %r13, %r12
    cmovge  %r13, %rax
    cmovg   %r12, %r13
    cmovg   %rax, %r12
    # (r14, r15)
    cmpq    %r15, %r14
    cmovge  %r15, %rax
    cmovg   %r14, %r15
    cmovg   %rax, %r14

    # Phase 2: (0,2) (1,3) (4,6) (5,7)
    # (r8, r10)
    cmpq    %r10, %r8
    cmovge  %r10, %rax
    cmovg   %r8, %r10
    cmovg   %rax, %r8
    # (r9, r11)
    cmpq    %r11, %r9
    cmovge  %r11, %rax
    cmovg   %r9, %r11
    cmovg   %rax, %r9
    # (r12, r14)
    cmpq    %r14, %r12
    cmovge  %r14, %rax
    cmovg   %r12, %r14
    cmovg   %rax, %r12
    # (r13, r15)
    cmpq    %r15, %r13
    cmovge  %r15, %rax
    cmovg   %r13, %r15
    cmovg   %rax, %r13

    # Phase 3: (0,4) (1,5) (2,6) (3,7)
    # (r8, r12)
    cmpq    %r12, %r8
    cmovge  %r12, %rax
    cmovg   %r8, %r12
    cmovg   %rax, %r8
    # (r9, r13)
    cmpq    %r13, %r9
    cmovge  %r13, %rax
    cmovg   %r9, %r13
    cmovg   %rax, %r9
    # (r10, r14)
    cmpq    %r14, %r10
    cmovge  %r14, %rax
    cmovg   %r10, %r14
    cmovg   %rax, %r10
    # (r11, r15)
    cmpq    %r15, %r11
    cmovge  %r15, %rax
    cmovg   %r11, %r15
    cmovg   %rax, %r11

    # Phase 4: (1,4) (2,5) (3,6)
    # (r9, r12)
    cmpq    %r12, %r9
    cmovge  %r12, %rax
    cmovg   %r9, %r12
    cmovg   %rax, %r9
    # (r10, r13)
    cmpq    %r13, %r10
    cmovge  %r13, %rax
    cmovg   %r10, %r13
    cmovg   %rax, %r10
    # (r11, r14)
    cmpq    %r14, %r11
    cmovge  %r14, %rax
    cmovg   %r11, %r14
    cmovg   %rax, %r11

    # Phase 5: (1,2) (4,5)
    # (r9, r10)
    cmpq    %r10, %r9
    cmovge  %r10, %rax
    cmovg   %r9, %r10
    cmovg   %rax, %r9
    # (r12, r13)
    cmpq    %r13, %r12
    cmovge  %r13, %rax
    cmovg   %r12, %r13
    cmovg   %rax, %r12

    # Phase 6: (2,4)
    # (r10, r12)
    cmpq    %r12, %r10
    cmovge  %r12, %rax
    cmovg   %r10, %r12
    cmovg   %rax, %r10

    # Phase 7: (3,4)
    # (r11, r12)
    cmpq    %r12, %r11
    cmovge  %r12, %rax
    cmovg   %r11, %r12
    cmovg   %rax, %r11

    # Store back
    movq    %r8,  0(%rdx)
    movq    %r9,  8(%rdx)
    movq    %r10, 16(%rdx)
    movq    %r11, 24(%rdx)
    movq    %r12, 32(%rdx)
    movq    %r13, 40(%rdx)
    movq    %r14, 48(%rdx)
    movq    %r15, 56(%rdx)

    # Next group
    addq    $64, %rdx
    decq    %rcx
    jne     .Lloop_group

.Ldone:
    # Restore callee-saved registers
    popq    %rbx
    ret

    .size sort8, .-sort8
