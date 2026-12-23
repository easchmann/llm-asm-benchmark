    .text
    .globl sort8
    .type sort8, @function

sort8:
    # n is in %rdi, a is in %rsi
    # We need to sort each group of 8 consecutive long elements
    # n is a multiple of 8
    # Number of groups = n / 8
    
    movq    %rdi, %rax
    sarq    $3, %rax          # %rax = n/8 = number of groups
    movq    %rsi, %rbx        # %rbx = pointer to array
    # We'll process each group of 8
    
    # If n/8 == 0, nothing to do
    testq   %rax, %rax
    je      .Ldone

    # Process each group
    movq    %rax, %rcx        # %rcx = group counter
    movq    %rbx, %rdx        # %rdx = current group pointer

.Lloop_group:
    # Load 8 longs (64 bytes = one 64-byte cache line)
    # We need to sort these 8 values
    
    # Strategy: Use a network of comparisons and swaps
    # For 8 elements, we can use sorting network:
    # There are known optimal sorting networks for 8 elements with 19 comparisons
    
    # Let's load 8 values into registers
    movq    0(%rdx),  %r8     # a[0]
    movq    8(%rdx),  %r9     # a[1]
    movq    16(%rdx), %r10    # a[2]
    movq    24(%rdx), %r11    # a[3]
    movq    32(%rdx), %r12    # a[4]
    movq    40(%rdx), %r13    # a[5]
    movq    48(%rdx), %r14    # a[6]
    movq    56(%rdx), %r15    # a[7]
    
    # Sorting network for 8 elements (19 comparisons)
    # Using the standard 8-element sorting network:
    # Compare-exchange pairs:
    # (0,4), (1,5), (2,6), (3,7)
    # (0,2), (1,3), (4,6), (5,7)
    # (0,1), (2,3), (4,5), (6,7)
    # (1,2), (3,4), (5,6)
    # (2,4), (3,5)
    # (1,3), (4,6)
    # (2,3), (4,5)
    
    # cmpxchg-style: compare two values, swap if needed
    # We'll implement compare-exchange using cmov
    
    # Phase 1: (0,4), (1,5), (2,6), (3,7)
    # For each pair, ensure first <= second
    
    # (r8, r12): a[0], a[4]
    cmpq    %r12, %r8
    cmovg   %r12, %r8      # if r8 > r12, r8 = r12
    cmovg   %r8, %r12      # if r12 > r8, r12 = r8  -- Wait, this is wrong
    
    # Let me redo this properly. 
    # Compare-exchange(a, b): if a > b, swap them. After: a <= b
    # 
    # For (r8, r12):
    #   cmp r12, r8  -> if r8 > r12, then swap
    #   We need: if r8 > r12, then r8 = r12 and r12 = old_r8
    
    # Let me use a different approach with temp variables
    
    # Actually, let me restructure. I'll use a helper pattern:
    # For compare-exchange between registers X and Y:
    #   cmp Y, X
    #   cmovg Y, X      # X = Y if X > Y
    #   cmovg X_old, Y  # but we lost X_old...
    
    # Better approach:
    #   cmp Y, X
    #   mov X, temp     # save X
    #   cmovg Y, X      # if X > Y, X = Y
    #   cmovg temp, Y   # if X_orig > Y, Y = X_orig
    
    # But this requires a temp register. Let me use the approach differently.
    
    # Alternative: use sub/add trick or just be careful.
    
    # Let me restart the sorting with a cleaner approach.
    
    # I'll use the following pattern for compare-exchange(rA, rB) ensuring rA <= rB:
    #   cmpq rB, rA
    #   jle .Lskip_A_B
    #   movq rA, rB
    #   movq rB_old... no this doesn't work directly.
    
    # Cleanest: save one, compare, conditional move both
    #   movq rA, %rax    # save rA
    #   cmpq rB, rA      
    #   cmovg rB, rA     # rA = rB if rA > rB
    #   cmovg %rax, rB   # rB = saved_rA if rA_orig > rB
    #   (but we overwrote rA before using it in cmovg for rB... no:
    #    cmpq rB, rA sets flags based on rB - rA (i.e., rA - rB for unsigned... 
    #    actually cmp src, dst computes dst - src and sets flags
    #    so cmpq rB, rA computes rA - rB
    #    cmovg moves if greater (unsigned) or use cmova
    #    For signed: cmovg is for signed >, cmova is for unsigned >
    #    We want: if rA > rB (signed), swap.
    #    cmpq rB, rA sets flags as if rA - rB
    #    cmovg: if SF != OF (signed greater) -> move
    #    So: cmpq rB, rA; cmovg rB, rA means: if rA > rB (signed), rA = rB
    #    Then: we need rB = old_rA if swap happened
    #    But old_rA is in %rax if we saved it.
    
    # Let me just implement it step by step.
    
    # Phase 1:
    # (0,4): r8, r12
    movq    %r8, %rax
    cmpq    %r12, %r8
    cmovg   %r12, %r8
    cmovg   %rax, %r12
    
    # (1,5): r9, r13
    movq    %r9, %rax
    cmpq    %r13, %r9
    cmovg   %r13, %r9
    cmovg   %rax, %r13
    
    # (2,6): r10, r14
    movq    %r10, %rax
    cmpq    %r14, %r10
    cmovg   %r14, %r10
    cmovg   %rax, %r14
    
    # (3,7): r11, r15
    movq    %r11, %rax
    cmpq    %r15, %r11
    cmovg   %r15, %r11
    cmovg   %rax, %r15
    
    # Phase 2:
    # (0,2): r8, r10
    movq    %r8, %rax
    cmpq    %r10, %r8
    cmovg   %r10, %r8
    cmovg   %rax, %r10
    
    # (1,3): r9, r11
    movq    %r9, %rax
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %rax, %r11
    
    # (4,6): r12, r14
    movq    %r12, %rax
    cmpq    %r14, %r12
    cmovg   %r14, %r12
    cmovg   %rax, %r14
    
    # (5,7): r13, r15
    movq    %r13, %rax
    cmpq    %r15, %r13
    cmovg   %r15, %r13
    cmovg   %rax, %r15
    
    # Phase 3:
    # (0,1): r8, r9
    movq    %r8, %rax
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %rax, %r9
    
    # (2,3): r10, r11
    movq    %r10, %rax
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rax, %r11
    
    # (4,5): r12, r13
    movq    %r12, %rax
    cmpq    %r13, %r12
    cmovg   %r13, %r12
    cmovg   %rax, %r13
    
    # (6,7): r14, r15
    movq    %r14, %rax
    cmpq    %r15, %r14
    cmovg   %r15, %r14
    cmovg   %rax, %r15
    
    # Phase 4:
    # (1,2): r9, r10
    movq    %r9, %rax
    cmpq    %r10, %r9
    cmovg   %r10, %r9
    cmovg   %rax, %r10
    
    # (3,4): r11, r12
    movq    %r11, %rax
    cmpq    %r12, %r11
    cmovg   %r12, %r11
    cmovg   %rax, %r12
    
    # (5,6): r13, r14
    movq    %r13, %rax
    cmpq    %r14, %r13
    cmovg   %r14, %r13
    cmovg   %rax, %r14
    
    # Phase 5:
    # (2,4): r10, r12
    movq    %r10, %rax
    cmpq    %r12, %r10
    cmovg   %r12, %r10
    cmovg   %rax, %r12
    
    # (3,5): r11, r13
    movq    %r11, %rax
    cmpq    %r13, %r11
    cmovg   %r13, %r11
    cmovg   %rax, %r13
    
    # Phase 6:
    # (1,3): r9, r11
    movq    %r9, %rax
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %rax, %r11
    
    # (4,6): r12, r14
    movq    %r12, %rax
    cmpq    %r14, %r12
    cmovg   %r14, %r12
    cmovg   %rax, %r14
    
    # Phase 7:
    # (2,3): r10, r11
    movq    %r10, %rax
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rax, %r11
    
    # (4,5): r12, r13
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
    ret
    
    .size sort8, .-sort8
