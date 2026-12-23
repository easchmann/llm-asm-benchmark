    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n
    # rsi = a
    # We need to process n/8 groups of 8 longs each.
    # Each group is 8 * 8 = 64 bytes = 16 qwords.
    
    # Save callee-saved registers we'll use
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = n (number of elements, multiple of 8)
    # rsi = pointer to array
    # number of groups = n / 8
    mov %rdi, %rbx
    shr $3, %rbx          # rbx = n/8 = number of groups
    
    # We'll process each group with a loop over groups.
    # For each group, we load 8 longs and sort them.
    
    # Let's use a simpler approach: for each group of 8 elements,
    # perform a sorting network.
    
    # Group pointer is in rsi.
    # We'll iterate over groups.
    
    # Actually, let me think about this more carefully.
    # n is the total number of elements. n/8 groups.
    # Each group has 8 consecutive elements.
    
    # Loop over groups:
    # r12 = group index (0 to n/8 - 1)
    
    # Let's use a while loop:
    # r12 = number of groups remaining
    
    mov %rbx, %r12         # r12 = number of groups
    
.L_groups_loop:
    test %r12, %r12
    jle .L_done
    
    # Process one group starting at rsi
    
    # Load 8 qwords from rsi into registers
    # We'll use: rbp, r13, r14, r15 for the 4 lower elements
    # and then... wait, we need 8 registers.
    # Let's use: rbp, r13, r14, r15, and then reload some from memory?
    # Better: use memory and register comparisons.
    
    # Actually, let me use a sorting network approach with explicit comparisons.
    # We'll load into 8 registers. Available callee-saved: rbx, rbp, r12-r15.
    # We're using rbx for something? No, rbx is no longer needed (we have r12 for count).
    # Wait, we need rsi for the base pointer. Let's keep rsi.
    # Registers available: rbx, rbp, r13, r14, r15, r12 (but r12 is our counter)
    # Let's not use r12 for data. Use rbx, rbp, r13, r14, r15, and two more...
    # We have: rax, rcx, rdx, rsi (base), rdi (can use after n is consumed)
    # Actually rdi had n, we can reuse it.
    # Let me use: rax, rcx, rdx, rbx, rbp, r13, r14, r15 for the 8 values.
    # rsi is the base pointer for the current group.
    # r12 is the remaining group count.
    
    # Load 8 qwords:
    mov (%rsi), %rax       # a[0]
    mov 8(%rsi), %rcx      # a[1]
    mov 16(%rsi), %rdx     # a[2]
    mov 24(%rsi), %rbx     # a[3]
    mov 32(%rsi), %rbp     # a[4]
    mov 40(%rsi), %r13     # a[5]
    mov 48(%rsi), %r14     # a[6]
    mov 56(%rsi), %r15     # a[7]
    
    # Now sort these 8 values using a sorting network.
    # Optimal comparison network for 8 elements: 19 comparisons.
    # One known network:
    
    # Compare-exchange (i,j): if reg[i] > reg[j], swap them.
    # Let me use the following network (from literature):
    
    # Layer 1: (0,1), (2,3), (4,5), (6,7)
    # Layer 2: (0,2), (1,3), (4,6), (5,7)
    # Layer 3: (0,4), (1,5), (2,6), (3,7)
    # Layer 4: (0,2), (1,4), (3,6), (5,7)
    # Layer 5: (1,3), (4,6)
    
    # Wait, that's only 17. Let me use a proper one.
    
    # Here's a standard 19-comparison network for sorting 8:
    
    # Step 1: Sort pairs
    # (0,1), (2,3), (4,5), (6,7)
    cmp %rcx, %rax
    cmovg %rcx, %rax   # if rax > rcx, swap: rax gets rcx
    cmovnge %rax, %rcx  # hmm, this is getting complex. Let me use a different approach.
    
    # Actually, cmovg/cmovnge for swapping is tricky. Let me use:
    # To swap a,b if a > b:
    #   t = a
    #   a = min(a,b)
    #   b = max(a,b)
    # But that's not straightforward with cmov.
    
    # Better: use explicit branchless swap or just use cmov properly.
    # min(a,b) = a < b ? a : b  => cmovl or cmovg
    # max(a,b) = a < b ? b : a
    
    # For a,b: 
    #   min = cmovl (if a < b, result is a, else b) -- actually:
    #   mov %rax, %rdt (temp)
    #   cmp %rcx, %rax
    #   cmovl %rax, %rcx  # no wait...
    
    # Let me just use a simple approach: for each compare-exchange (i,j):
    #   cmp reg_i, reg_j
    #   cmovg reg_j, reg_i   # if reg_i > reg_j, reg_i = reg_j (reg_i becomes min)
    #   cmovnge reg_i, reg_j  # if NOT reg_i > reg_j (i.e., reg_i <= reg_j), reg_j = old reg_i
    #   Wait, after first cmovg, reg_i changed. We need to save.
    
    # Correct swap using cmov:
    #   Given we want: if r1 > r2, then (r1,r2) = (r2,r1)
    #   cmp r1, r2
    #   cmovg r2, r1    # r1 = r2 (r1 was > r2)
    #   cmovnge r1, r2  # r2 = r1... but r1 was just modified!
    
    # This doesn't work directly. We need a temp.
    # Alternative: 
    #   min_val = min(r1, r2)
    #   max_val = max(r1, r2)
    #   Use cmov with a temporary.
    
    # Or just use branches. For 19 comparisons, branches are fine.
    # Let me use simple branches for clarity.
    
    # Actually, let me restart with a cleaner approach using branches.
    
    # Reset: we already loaded into rax, rcx, rdx, rbx, rbp, r13, r14, r15
    # But I started modifying rax above. Let me reload.
    
    mov (%rsi), %rax
    mov 8(%rsi), %rcx
    mov 16(%rsi), %rdx
    mov 24(%rsi), %rbx
    mov 32(%rsi), %rbp
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15
    
    # Compare-exchange macro using branches:
    # CE(a, b): if a > b, swap a and b
    
    # (0,1): rax, rcx
    cmp %rcx, %rax
    jle .L_ce_01_skip
    xchg %rax, %rcx
.L_ce_01_skip:
    
    # (2,3): rdx, rbx
    cmp %rbx, %rdx
    jle .L_ce_23_skip
    xchg %rdx, %rbx
.L_ce_23_skip:
    
    # (4,5): rbp, r13
    cmp %r13, %rbp
    jle .L_ce_45_skip
    xchg %rbp, %r13
.L_ce_45_skip:
    
    # (6,7): r14, r15
    cmp %r15, %r14
    jle .L_ce_67_skip
    xchg %r14, %r15
.L_ce_67_skip:
    
    # (0,2): rax, rdx
    cmp %rdx, %rax
    jle .L_ce_02_skip
    xchg %rax, %rdx
.L_ce_02_skip:
    
    # (1,3): rcx, rbx
    cmp %rbx, %rcx
    jle .L_ce_13_skip
    xchg %rcx, %rbx
.L_ce_13_skip:
    
    # (4,6): rbp, r14
    cmp %r14, %rbp
    jle .L_ce_46_skip
    xchg %rbp, %r14
.L_ce_46_skip:
    
    # (5,7): r13, r15
    cmp %r15, %r13
    jle .L_ce_57_skip
    xchg %r13, %r15
.L_ce_57_skip:
    
    # (0,4): rax, rbp
    cmp %rbp, %rax
    jle .L_ce_04_skip
    xchg %rax, %rbp
.L_ce_04_skip:
    
    # (1,5): rcx, r13
    cmp %r13, %rcx
    jle .L_ce_15_skip
    xchg %rcx, %r13
.L_ce_15_skip:
    
    # (2,6): rdx, r14
    cmp %r14, %rdx
    jle .L_ce_26_skip
    xchg %rdx, %r14
.L_ce_26_skip:
    
    # (3,7): rbx, r15
    cmp %r15, %rbx
    jle .L_ce_37_skip
    xchg %rbx, %r15
.L_ce_37_skip:
    
    # (0,2): rax, rdx
    cmp %rdx, %rax
    jle .L_ce_02b_skip
    xchg %rax, %rdx
.L_ce_02b_skip:
    
    # (1,4): rcx, rbp
    cmp %rbp, %rcx
    jle .L_ce_14_skip
    xchg %rcx, %rbp
.L_ce_14_skip:
    
    # (3,6): rbx, r14
    cmp %r14, %rbx
    jle .L_ce_36_skip
    xchg %rbx, %r14
.L_ce_36_skip:
    
    # (5,7): r13, r15
    cmp %r15, %r13
    jle .L_ce_57b_skip
    xchg %r13, %r15
.L_ce_57b_skip:
    
    # (1,3): rcx, rbx
    cmp %rbx, %rcx
    jle .L_ce_13b_skip
    xchg %rcx, %rbx
.L_ce_13b_skip:
    
    # (4,6): rbp, r14
    cmp %r14, %rbp
    jle .L_ce_46b_skip
    xchg %rbp, %r14
.L_ce_46b_skip:
    
    # (2,4): rdx, rbp
    cmp %rbp, %rdx
    jle .L_ce_24_skip
    xchg %rdx, %rbp
.L_ce_24_skip:
    
    # (3,5): rbx, r13
    cmp %r13, %rbx
    jle .L_ce_35_skip
    xchg %rbx, %r13
.L_ce_35_skip:
    
    # Now rax, rcx, rdx, rbx, rbp, r13, r14, r15 should be sorted.
    # Write back:
    mov %rax, (%rsi)
    mov %rcx, 8(%rsi)
    mov %rdx, 16(%rsi)
    mov %rbx, 24(%rsi)
    mov %rbp, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)
    
    # Advance to next group
    add $64, %rsi
    dec %r12
    jmp .L_groups_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size sort8, .-sort8
