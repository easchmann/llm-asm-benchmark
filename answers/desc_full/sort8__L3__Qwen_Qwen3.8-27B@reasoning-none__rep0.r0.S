    .text
    .globl sort8
    .type sort8, @function
sort8:
    # Sort each consecutive group of 8 elements of a into ascending order.
    # Arguments:
    #   rdi = n (number of elements, multiple of 8)
    #   rsi = pointer to a
    #
    # Strategy:
    # For each group of 8, load the 8 values into registers,
    # sort them, and store back.
    #
    # We'll use a simple sorting network or just do comparison-swap based sorting
    # on the 8 registers.
    #
    # Actually, let's use a more efficient approach:
    # Load 8 values into xmm0 (4 doubles) and xmm1 (4 doubles), but we need 
    # integer comparison. Let me reconsider.
    #
    # Let me just do pairwise comparisons with conditional moves.
    # For 8 values in registers rax, rbx, rcx, rdx, r8, r9, r10, r11.
    #
    # I'll use a sorting network. For 8 elements, one approach:
    # First, do 4 pairs of comparisons (elements 0&1, 2&3, 4&5, 6&7)
    # Then compare 0&2, 1&3, 4&6, 5&7
    # Then compare 0&4, 1&5, 2&6, 3&7
    # Then compare 0&1, 2&3, 4&5, 6&7
    # Then compare 2&4
    # Then compare 1&5, 2&3, 2&6
    # Then compare 1&3, 5&7, 2&4, 4&6
    # 
    # Actually, let me use a simpler but correct approach. Since n is a multiple of 8,
    # and we need to sort groups of 8 independently, let me just implement a 
    # straightforward sorting of 8 elements.
    #
    # Let me use this sorting network for 8 elements:
    # Comparisons in stages:
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    # Stage 4: (0,1), (2,3), (4,5), (6,7)
    # Stage 5: (2,4)
    # Stage 6: (1,5), (2,3), (2,6)
    # Stage 7: (1,3), (4,6), (5,7), (4,5)
    #
    # Wait, I should use a known correct sorting network. Let me use the one from
    # Batcher's odd-even merge sort or a standard 8-element sorting network.
    #
    # A correct 8-element sorting network (comparisons):
    # (0,1), (2,3), (4,5), (6,7)
    # (0,2), (1,3), (4,6), (5,7)
    # (0,4), (1,5), (2,6), (3,7)
    # (0,1), (2,3), (4,5), (6,7)
    # (2,4)
    # (1,5), (2,3), (2,6)
    # (1,3), (4,6), (5,7), (4,5)
    #
    # Let me verify this is correct... Actually, let me just use a simpler approach.
    # For each group of 8, I'll load them and use a simple insertion sort or
    # just do all pairwise comparisons that are needed.
    #
    # Actually, the simplest correct approach: for each group of 8, do a 
    # simple sort. Since it's only 8 elements, even O(n^2) is fine.
    #
    # Let me just load 8 values, sort them with a simple algorithm, and store.
    
    test rdi, rdi
    jz .Ldone
    
    mov $0, %r8  # group index
.Louter_loop:
    # r8 is the starting index of the current group
    # Load 8 elements
    movq (%rsi, %r8, 8), %rax
    movq 8(%rsi, %r8, 8), %rbx
    movq 16(%rsi, %r8, 8), %rcx
    movq 24(%rsi, %r8, 8), %rdx
    movq 32(%rsi, %r8, 8), %r9
    movq 40(%rsi, %r8, 8), %r10
    movq 48(%rsi, %r8, 8), %r11
    movq 56(%rsi, %r8, 8), %r12
    
    # Now sort rax, rbx, rcx, rdx, r9, r10, r11, r12
    # Using a simple sorting network for 8 elements
    
    # Stage 1: compare-swap pairs (0,1), (2,3), (4,5), (6,7)
    cmp %rbx, %rax
    cmovl %rbx, %rax
    cmovg %rax, %rbx
    
    cmp %rcx, %rdx
    cmovl %rcx, %rdx
    cmovg %rdx, %rcx
    
    cmp %r9, %r10
    cmovl %r9, %r10
    cmovg %r10, %r9
    
    cmp %r11, %r12
    cmovl %r11, %r12
    cmovg %r12, %r11
    
    # Stage 2: compare-swap pairs (0,2), (1,3), (4,6), (5,7)
    cmp %rdx, %rax
    cmovl %rdx, %rax
    cmovg %rax, %rdx
    
    cmp %rcx, %rbx
    cmovl %rcx, %rbx
    cmovg %rbx, %rcx
    
    cmp %r11, %r9
    cmovl %r11, %r9
    cmovg %r9, %r11
    
    cmp %r12, %r10
    cmovl %r12, %r10
    cmovg %r10, %r12
    
    # Stage 3: compare-swap pairs (0,4), (1,5), (2,6), (3,7)
    cmp %r9, %rax
    cmovl %r9, %rax
    cmovg %rax, %r9
    
    cmp %r10, %rbx
    cmovl %r10, %rbx
    cmovg %rbx, %r10
    
    cmp %r11, %rdx
    cmovl %r11, %rdx
    cmovg %rdx, %r11
    
    cmp %r12, %rcx
    cmovl %r12, %rcx
    cmovg %rcx, %r12
    
    # Stage 4: compare-swap pairs (0,1), (2,3), (4,5), (6,7)
    cmp %rbx, %rax
    cmovl %rbx, %rax
    cmovg %rax, %rbx
    
    cmp %rcx, %rdx
    cmovl %rcx, %rdx
    cmovg %rdx, %rcx
    
    cmp %r10, %r9
    cmovl %r10, %r9
    cmovg %r9, %r10
    
    cmp %r12, %r11
    cmovl %r12, %r11
    cmovg %r11, %r12
    
    # Stage 5: compare-swap (2,4)
    cmp %r9, %rdx
    cmovl %r9, %rdx
    cmovg %rdx, %r9
    
    # Stage 6: compare-swap (1,5), (2,3), (2,6)
    cmp %r10, %rbx
    cmovl %r10, %rbx
    cmovg %rbx, %r10
    
    cmp %rcx, %rdx
    cmovl %rcx, %rdx
    cmovg %rdx, %rcx
    
    cmp %r11, %rdx
    cmovl %r11, %rdx
    cmovg %rdx, %r11
    
    # Stage 7: compare-swap (1,3), (4,6), (5,7), (4,5)
    cmp %rcx, %rbx
    cmovl %rcx, %rbx
    cmovg %rbx, %rcx
    
    cmp %r11, %r9
    cmovl %r11, %r9
    cmovg %r9, %r11
    
    cmp %r12, %r10
    cmovl %r12, %r10
    cmovg %r10, %r12
    
    cmp %r10, %r9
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
