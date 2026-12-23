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

    movq    %rdi, %rax
    sarq    $3, %rax          # %rax = n/8 = number of groups
    movq    %rsi, %rbx        # %rbx = pointer to array

    # If n/8 == 0, nothing to do
    testq   %rax, %rax
    je      .Ldone

    # Process each group
    movq    %rax, %rcx        # %rcx = group counter
    movq    %rbx, %rdx        # %rdx = current group pointer

.Lloop_group:
    # Load 8 longs (64 bytes)
    movq    0(%rdx),  %r8     # a[0]
    movq    8(%rdx),  %r9     # a[1]
    movq    16(%rdx), %r10    # a[2]
    movq    24(%rdx), %r11    # a[3]
    movq    32(%rdx), %r12    # a[4]
    movq    40(%rdx), %r13    # a[5]
    movq    48(%rdx), %r14    # a[6]
    movq    56(%rdx), %r15    # a[7]
    
    # Sorting network for 8 elements (19 comparisons)
    # Each compare-exchange ensures first <= second
    
    # Phase 1: (0,4), (1,5), (2,6), (3,7)
    # (r8, r12): a[0], a[4]
    movq    %r8, %rax
    cmpq    %r12, %r8
    cmovg   %r12, %r8
    cmovg   %rax, %r12
    
    # (r9, r13): a[1], a[5]
    movq    %r9, %rax
    cmpq    %r13, %r9
    cmovg   %r13, %r9
    cmovg   %rax, %r13
    
    # (r10, r14): a[2], a[6]
    movq    %r10, %rax
    cmpq    %r14, %r10
    cmovg   %r14, %r10
    cmovg   %rax, %r14
    
    # (r11, r15): a[3], a[7]
    movq    %r11, %rax
    cmpq    %r15, %r11
    cmovg   %r15, %r11
    cmovg   %rax, %r15
    
    # Phase 2: (0,2), (1,3), (4,6), (5,7)
    # (r8, r10): a[0], a[2]
    movq    %r8, %rax
    cmpq    %r10, %r8
    cmovg   %r10, %r8
    cmovg   %rax, %r10
    
    # (r9, r11): a[1], a[3]
    movq    %r9, %rax
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %rax, %r11
    
    # (r12, r14): a[4], a[6]
    movq    %r12, %rax
    cmpq    %r14, %r12
    cmovg   %r14, %r12
    cmovg   %rax, %r14
    
    # (r13, r15): a[5], a[7]
    movq    %r13, %rax
    cmpq    %r15, %r13
    cmovg   %r15, %r13
    cmovg   %rax, %r15
    
    # Phase 3: (0,1), (2,3), (4,5), (6,7)
    # (r8, r9): a[0], a[1]
    movq    %r8, %rax
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %rax, %r9
    
    # (r10, r11): a[2], a[3]
    movq    %r10, %rax
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rax, %r11
    
    # (r12, r13): a[4], a[5]
    movq    %r12, %rax
    cmpq    %r13, %r12
    cmovg   %r13, %r12
    cmovg   %rax, %r13
    
    # (r14, r15): a[6], a[7]
    movq    %r14, %rax
    cmpq    %r15, %r14
    cmovg   %r15, %r14
    cmovg   %rax, %r15
    
    # Phase 4: (1,2), (3,4), (5,6)
    # (r9, r10): a[1], a[2]
    movq    %r9, %rax
    cmpq    %r10, %r9
    cmovg   %r10, %r9
    cmovg   %rax, %r10
    
    # (r11, r12): a[3], a[4]
    movq    %r11, %rax
    cmpq    %r12, %r11
    cmovg   %r12, %r11
    cmovg   %rax, %r12
    
    # (r13, r14): a[5], a[6]
    movq    %r13, %rax
    cmpq    %r14, %r13
    cmovg   %r14, %r13
    cmovg   %rax, %r14
    
    # Phase 5: (2,4), (3,5)
    # (r10, r12): a[2], a[4]
    movq    %r10, %rax
    cmpq    %r12, %r10
    cmovg   %r12, %r10
    cmovg   %rax, %r12
    
    # (r11, r13): a[3], a[5]
    movq    %r11, %rax
    cmpq    %r13, %r11
    cmovg   %r13, %r11
    cmovg   %rax, %r13
    
    # Phase 6: (1,3), (4,6)
    # (r9, r11): a[1], a[3]
    movq    %r9, %rax
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %rax, %r11
    
    # (r12, r14): a[4], a[6]
    movq    %r12, %rax
    cmpq    %r14, %r12
    cmovg   %r14, %r12
    cmovg   %rax, %r14
    
    # Phase 7: (2,3), (4,5)
    # (r10, r11): a[2], a[3]
    movq    %r10, %rax
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rax, %r11
    
    # (r12, r13): a[4], a[5]
    movq    %r12, %rax
    cmpq    %r13, %r12
    cmovg   %r13, %r12
    cmovg   %rax, %r13
    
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
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    
    .size sort8, .-sort8
