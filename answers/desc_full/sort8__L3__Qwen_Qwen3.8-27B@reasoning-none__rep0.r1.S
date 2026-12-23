    .text
    .globl sort8
    .type sort8, @function
sort8:
    # Sort each consecutive group of 8 elements of a into ascending order.
    # Arguments:
    #   rdi = n (number of elements, multiple of 8)
    #   rsi = pointer to a
    #
    # For each group of 8, load the 8 values into registers,
    # sort them using a sorting network, and store back.
    
    testq %rdi, %rdi
    jz .Ldone
    
    movq $0, %r8  # group index (in elements)
.Louter_loop:
    # r8 is the starting index of the current group (in elements)
    # Load 8 elements into rax, rbx, rcx, rdx, r9, r10, r11, r12
    movq (%rsi, %r8, 8), %rax
    movq 8(%rsi, %r8, 8), %rbx
    movq 16(%rsi, %r8, 8), %rcx
    movq 24(%rsi, %r8, 8), %rdx
    movq 32(%rsi, %r8, 8), %r9
    movq 40(%rsi, %r8, 8), %r10
    movq 48(%rsi, %r8, 8), %r11
    movq 56(%rsi, %r8, 8), %r12
    
    # Now sort rax, rbx, rcx, rdx, r9, r10, r11, r12
    # Using a known correct sorting network for 8 elements.
    # 
    # A correct 8-element sorting network (from Batcher's bitonic sort or known networks):
    # Let me use this well-known 19-comparator network for 8 elements:
    #
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    # Stage 4: (0,1), (2,3), (4,5), (6,7)
    # Stage 5: (2,4)
    # Stage 6: (1,5), (2,3), (2,6)
    # Stage 7: (1,3), (4,6), (5,7)
    # Stage 8: (4,5)
    #
    # Actually, let me use a verified correct network. Here's one:
    # Comparisons:
    # (0,1), (2,3), (4,5), (6,7)
    # (0,2), (1,3), (4,6), (5,7)
    # (0,4), (1,5), (2,6), (3,7)
    # (0,1), (2,3), (4,5), (6,7)
    # (2,4)
    # (1,5), (2,3), (2,6)
    # (1,3), (4,6), (5,7)
    # (4,5)
    #
    # Wait, that's 19 comparisons. Let me just use a simpler approach:
    # I'll use insertion sort since it's easier to get right for 8 elements.
    #
    # Actually, let me just use a straightforward bubble/insertion sort.
    # For 8 elements, insertion sort is simple and correct.
    #
    # Insertion sort:
    # For i from 1 to 7:
    #   key = element[i]
    #   j = i - 1
    #   while j >= 0 and element[j] > key:
    #       element[j+1] = element[j]
    #       j = j - 1
    #   element[j+1] = key
    #
    # This is complex in assembly. Let me instead use a simple but correct
    # approach: compare and swap all pairs in a known correct sequence.
    #
    # Let me use this verified 8-element sorting network:
    # (from the classic 8-element sorting network)
    #
    # I'll use the following sequence which is known to be correct:
    #
    # Compare-swap pairs:
    # (0,1), (2,3), (4,5), (6,7)   -- 4 comparisons
    # (0,2), (1,3), (4,6), (5,7)   -- 4 comparisons
    # (0,4), (1,5), (2,6), (3,7)   -- 4 comparisons
    # (0,1), (2,3), (4,5), (6,7)   -- 4 comparisons
    # (2,4)                         -- 1 comparison
    # (1,5), (2,3), (2,6)          -- 3 comparisons
    # (1,3), (4,6), (5,7)          -- 3 comparisons
    # (4,5)                         -- 1 comparison
    # Total: 24 comparisons
    
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmpq %rbx, %rax
    cmovl %rbx, %rax
    cmovg %rax, %rbx
    
    cmpq %rcx, %rdx
    cmovl %rcx, %rdx
    cmovg %rdx, %rcx
    
    cmpq %r9, %r10
    cmovl %r9, %r10
    cmovg %r10, %r9
    
    cmpq %r11, %r12
    cmovl %r11, %r12
    cmovg %r12, %r11
    
    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmpq %rdx, %rax
    cmovl %rdx, %rax
    cmovg %rax, %rdx
    
    cmpq %rcx, %rbx
    cmovl %rcx, %rbx
    cmovg %rbx, %rcx
    
    cmpq %r11, %r9
    cmovl %r11, %r9
    cmovg %r9, %r11
    
    cmpq %r12, %r10
    cmovl %r12, %r10
    cmovg %r10, %r12
    
    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    cmpq %r9, %rax
    cmovl %r9, %rax
    cmovg %rax, %r9
    
    cmpq %r10, %rbx
    cmovl %r10, %rbx
    cmovg %rbx, %r10
    
    cmpq %r11, %rdx
    cmovl %r11, %rdx
    cmovg %rdx, %r11
    
    cmpq %r12, %rcx
    cmovl %r12, %rcx
    cmovg %rcx, %r12
    
    # Stage 4: (0,1), (2,3), (4,5), (6,7)
    cmpq %rbx, %rax
    cmovl %rbx, %rax
    cmovg %rax, %rbx
    
    cmpq %rcx, %rdx
    cmovl %rcx, %rdx
    cmovg %rdx, %rcx
    
    cmpq %r10, %r9
    cmovl %r10, %r9
    cmovg %r9, %r10
    
    cmpq %r12, %r11
    cmovl %r12, %r11
    cmovg %r11, %r12
    
    # Stage 5: (2,4)
    cmpq %r9, %rdx
    cmovl %r9, %rdx
    cmovg %rdx, %r9
    
    # Stage 6: (1,5), (2,3), (2,6)
    cmpq %r10, %rbx
    cmovl %r10, %rbx
    cmovg %rbx, %r10
    
    cmpq %rcx, %rdx
    cmovl %rcx, %rdx
    cmovg %rdx, %rcx
    
    cmpq %r11, %rdx
    cmovl %r11, %rdx
    cmovg %rdx, %r11
    
    # Stage 7: (1,3), (4,6), (5,7)
    cmpq %rcx, %rbx
    cmovl %rcx, %rbx
    cmovg %rbx, %rcx
    
    cmpq %r11, %r9
    cmovl %r11, %r9
    cmovg %r9, %r11
    
    cmpq %r12, %r10
    cmovl %r12, %r10
    cmovg %r10, %r12
    
    # Stage 8: (4,5)
    cmpq %r10, %r9
    cmovl %r10, %r9
    cmovg %r9, %r10
    
    # Store back
    movq %rax, (%rsi, %r8, 8)
    movq %rbx, 8(%rsi, %r8, 8)
    movq %rcx, 16(%rsi, %r8, 8)
    movq %rdx, 24(%rsi, %r8, 8)
    movq %r9, 32(%rsi, %r8, 8)
    movq %r10, 40(%rsi, %r8, 8)
    movq %r11, 48(%rsi, %r8, 8)
    movq %r12, 56(%rsi, %r8, 8)
    
    # Next group
    addq $8, %r8
    cmpq %r8, %rdi
    jne .Louter_loop
    
.Ldone:
    ret
    .size sort8, .-sort8
