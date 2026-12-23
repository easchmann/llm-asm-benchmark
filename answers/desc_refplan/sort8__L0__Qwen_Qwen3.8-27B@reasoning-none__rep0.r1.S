    .text
    .globl sort8

sort8:
    # System V: rdi = n, rsi = a
    # n is a positive multiple of 8

    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Set up: rsi = pointer to current group, r12 = number of groups remaining
    movq %rdi, %r12
    shrq $3, %r12            # number of 8-element groups

.Lgroup_loop:
    testq %r12, %r12
    je .Lall_done

    # Load 8 elements from current group (pointed to by rsi)
    movq 0*8(%rsi), %r13
    movq 1*8(%rsi), %r14
    movq 2*8(%rsi), %r15
    movq 3*8(%rsi), %r8
    movq 4*8(%rsi), %r9
    movq 5*8(%rsi), %r10
    movq 6*8(%rsi), %r11
    movq 7*8(%rsi), %rbp

    # Compare-exchange network, 19 steps
    # Each: if elem[i] > elem[j], swap
    # Using cmovg (signed greater) to avoid branches

    # (0,1): r13, r14
    movq %r13, %rax
    cmpq %r14, %rax
    cmovg %r14, %rax        # rax = max(r13, r14)? No wait.
    # We want: if r13 > r14, then r13 = r14, r14 = old_r13
    # Let me redo this properly with cmov.
    # if a > b: a = b, b = old_a
    # tmp = a; a = b; if old_a > b: a = b, b = tmp  -- this is tricky
    # Better: use two cmovs
    # (0,1): r13, r14
    movq %r13, %rax         # rax = r13
    cmpq %r14, %rax         # rax > r14?
    cmovg %rax, %r14        # if r13 > r14, r14 = r13
    cmovg %r14, %r13        # if r13 > r14, r13 = r14 (original r14)
    # Wait, this is wrong because r14 was modified by the first cmovg.
    
    # Let me restart with correct cmov logic.
    # For compare-exchange (i, j): if reg[i] > reg[j], swap them.
    # tmp = reg[i]
    # reg[i] = min(reg[i], reg[j])  -> cmovg reg[j], reg[i]  (if reg[i] > reg[j], reg[i] = reg[j])
    # reg[j] = max(reg[i], reg[j])  -> but we need the original comparison result
    # Actually:
    # cmp reg[j], reg[i]   # sets flags based on reg[i] - reg[j]
    # cmovg reg[j], reg[i] # if reg[i] > reg[j], reg[i] = reg[j]
    # Now reg[i] = min(original reg[i], original reg[j])
    # For reg[j] = max(original reg[i], original reg[j]):
    # We need to know if the swap happened. If it did, reg[j] = original reg[i] = tmp
    # We can use: after the first cmovg, if a swap happened, reg[i] = original reg[j], and reg[j] should be original reg[i].
    # So: if (original reg[i] > original reg[j]) reg[j] = tmp
    # But the flags from the initial cmp are still valid!
    # So:
    # tmp = reg[i]
    # cmp reg[j], reg[i]     # flags: Z, S, O based on reg[i] - reg[j]
    # cmovg reg[j], reg[i]   # if reg[i] > reg[j], reg[i] = reg[j]
    # cmovg tmp, reg[j]      # if reg[i] > reg[j] (original), reg[j] = tmp = original reg[i]
    
    # Let me redo all 19 steps with this pattern.
    # First, let me restore the loaded values and start fresh.
    
    # Actually, let me just rewrite the whole thing correctly.
    
    # (0,1): r13 (elem0), r14 (elem1)
    movq %r13, %rax         # rax = elem0
    cmpq %r13, %r14         # r14 - r13, so if r13 > r14, OF=0, SF!=ZF... 
    # Wait, let's be more careful.
    # cmp src, dst: dst - src
    # We want to check if elem0 > elem1, i.e., r13 > r14
    # cmpq %r14, %r13: r13 - r14. If r13 > r14, CF=0, SF=0 (assuming no overflow), so 'g' condition is true.
    # But using cmpq %r14, %r13 modifies flags. Then:
    # cmovg %r14, %r13: if r13 > r14, r13 = r14
    # cmovg %rax, %r14: if r13 > r14 (original, flags still valid), r14 = rax = original r13
    
    # OK let me just do it step by step.
    
    # I'll use a helper macro-like approach in my head.
    # For pair (rI, rJ):
    #   mov rI, rax
    #   cmp rJ, rI      # rI - rJ
    #   cmovg rJ, rI    # if rI > rJ, rI = rJ
    #   cmovg rax, rJ   # if rI > rJ, rJ = rax (original rI)
    
    # Step 1: (0,1) -> r13, r14
    movq %r13, %rax
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovg %rax, %r14

    # Step 2: (2,3) -> r15, r8
    movq %r15, %rax
    cmpq %r8, %r15
    cmovg %r8, %r15
    cmovg %rax, %r8

    # Step 3: (4,5) -> r9, r10
    movq %r9, %rax
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovg %rax, %r10

    # Step 4: (6,7) -> r11, rbp
    movq %r11, %rax
    cmpq %rbp, %r11
    cmovg %rbp, %r11
    cmovg %rax, %rbp

    # Step 5: (0,2) -> r13, r15
    movq %r13, %rax
    cmpq %r15, %r13
    cmovg %r15, %r13
    cmovg %rax, %r15

    # Step 6: (1,3) -> r14, r8
    movq %r14, %rax
    cmpq %r8, %r14
    cmovg %r8, %r14
    cmovg %rax, %r8

    # Step 7: (4,6) -> r9, r11
    movq %r9, %rax
    cmpq %r11, %r9
    cmovg %r11, %r9
    cmovg %rax, %r11

    # Step 8: (5,7) -> r10, rbp
    movq %r10, %rax
    cmpq %rbp, %r10
    cmovg %rbp, %r10
    cmovg %rax, %rbp

    # Step 9: (1,2) -> r14, r15
    movq %r14, %rax
    cmpq %r15, %r14
    cmovg %r15, %r14
    cmovg %rax, %r15

    # Step 10: (5,6) -> r10, r11
    movq %r10, %rax
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovg %rax, %r11

    # Step 11: (0,4) -> r13, r9
    movq %r13, %rax
    cmpq %r9, %r13
    cmovg %r9, %r13
    cmovg %rax, %r9

    # Step 12: (3,7) -> r8, rbp
    movq %r8, %rax
    cmpq %rbp, %r8
    cmovg %rbp, %r8
    cmovg %rax, %rbp

    # Step 13: (1,5) -> r14, r10
    movq %r14, %rax
    cmpq %r10, %r14
    cmovg %r10, %r14
    cmovg %rax, %r10

    # Step 14: (2,6) -> r15, r11
    movq %r15, %rax
    cmpq %r11, %r15
    cmovg %r11, %r15
    cmovg %rax, %r11

    # Step 15: (1,4) -> r14, r9
    movq %r14, %rax
    cmpq %r9, %r14
    cmovg %r9, %r14
    cmovg %rax, %r9

    # Step 16: (3,6) -> r8, r11
    movq %r8, %rax
    cmpq %r11, %r8
    cmovg %r11, %r8
    cmovg %rax, %r11

    # Step 17: (2,4) -> r15, r9
    movq %r15, %rax
    cmpq %r9, %r15
    cmovg %r9, %r15
    cmovg %rax, %r9

    # Step 18: (3,5) -> r8, r10
    movq %r8, %rax
    cmpq %r10, %r8
    cmovg %r10, %r8
    cmovg %rax, %r10

    # Step 19: (3,4) -> r8, r9
    movq %r8, %rax
    cmpq %r9, %r8
    cmovg %r9, %r8
    cmovg %rax, %r9

    # Store 8 sorted elements back
    movq %r13, 0*8(%rsi)
    movq %r14, 1*8(%rsi)
    movq %r15, 2*8(%rsi)
    movq %r8,  3*8(%rsi)
    movq %r9,  4*8(%rsi)
    movq %r10, 5*8(%rsi)
    movq %r11, 6*8(%rsi)
    movq %rbp, 7*8(%rsi)

    # Advance to next group
    addq $64, %rsi
    decq %r12
    jmp .Lgroup_loop

.Lall_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
