    .text
    .globl sort8
    .type sort8, @function

sort8:
    # Arguments: %rdi = n, %rsi = a
    # We will use %rbx, %r12-r15 which are callee-saved
    # Also we use %r8-%r11 which are caller-saved (fine to clobber)
    # We need 8 registers for data.
    # Let's use:
    # v0 -> %r12
    # v1 -> %r13
    # v2 -> %r14
    # v3 -> %r15
    # v4 -> %r8
    # v5 -> %r9
    # v6 -> %r10
    # v7 -> %r11
    
    # Loop counter: %rcx
    # Pointer: %rdx (to save %rsi? No, we can use %rsi directly and restore or just use a different reg)
    # Let's use %rdx for the current pointer to be safe and simple, and %rsi is not touched?
    # Actually, %rsi is an input arg. We shouldn't clobber it if we want to be clean, but usually
    # in a leaf-ish function or if we save/restore, it's fine. 
    # Let's just push callee saved regs we use: rbx, r12, r13, r14, r15.
    # We don't strictly need to preserve %rsi if we don't use it after load, but it's good practice.
    # However, we don't need %rbx for pointer if we use %rdx.
    # So callee saved: r12, r13, r14, r15.

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rcx      # rcx = n
    movq    %rsi, %rdx      # rdx = pointer to array
    
    # If n < 8, do nothing. But n is multiple of 8 and positive.
    # Loop n/8 times.
    shrq    $3, %rcx        # rcx = n / 8

    testq   %rcx, %rcx
    jz      .Lsort8_end

.Lsort8_loop:
    # Load 8 longs
    movq    (%rdx),      %r12  # v[0]
    movq    8(%rdx),     %r13  # v[1]
    movq    16(%rdx),    %r14  # v[2]
    movq    24(%rdx),    %r15  # v[3]
    movq    32(%rdx),    %r8   # v[4]
    movq    40(%rdx),    %r9   # v[5]
    movq    48(%rdx),    %r10  # v[6]
    movq    56(%rdx),    %r11  # v[7]

    # Sorting Network for 8 elements
    # NET:
    # 0: 0,1
    # 1: 2,3
    # 2: 4,5
    # 3: 6,7
    # 4: 0,2
    # 5: 1,3
    # 6: 4,6
    # 7: 5,7
    # 8: 1,2
    # 9: 5,6
    # 10: 0,4
    # 11: 3,7
    # 12: 1,5
    # 13: 2,6
    # 14: 1,4
    # 15: 3,6
    # 16: 2,4
    # 17: 3,5
    # 18: 3,4

    # Helper macro logic for comparator (i, j) where regs are Ri, Rj
    # if Ri > Rj, swap.
    # We can do:
    # cmpq Ri, Rj
    # cmovgq Rj, Ri  # Ri = min(Ri, Rj)
    # cmovlq Ri_orig, Rj? No, we need original Ri.
    # Actually, simpler:
    # We can use a temporary register? We have no free GPRs?
    # We used r12, r13, r14, r15, r8, r9, r10, r11 for data.
    # We have %rax, %rdx (ptr), %rcx (count).
    # We can use %rax as a temporary for the swap logic if needed, or we can use the property:
    # min = (a+b) - |a-b|? No, overflow risks.
    # Let's stick to cmov.
    # To swap A and B if A > B:
    # We want A_new = min(A, B), B_new = max(A, B).
    # 
    # Sequence:
    # movq A, RAX   # Save A
    # cmpq A, B
    # cmovgq B, A   # If A > B, A becomes B (Min)
    # cmovlq RAX, B # If A < B (original), B becomes A (Max). Note: cmovl checks SF != OF? No, cmovl is "Less" (SF != OF). 
    #                # If A < B, then SF=1, OF=0 (assuming no overflow) -> Less. 
    #                # If A > B, we already swapped A. B is still B. We don't want to change B in this case.
    #                # Wait. If A > B, condition A < B is false. So B stays B. 
    #                # But we want B to become A_original.
    #                # So this logic is flawed.
    #
    # Let's trace:
    # A=5, B=3. A > B.
    # 1. RAX = 5
    # 2. cmp 5, 3 -> SF=0, OF=0, CF=0. Flags indicate 5 > 3.
    # 3. cmovg B, A -> A = 3. (A is now 3)
    # 4. cmovl RAX, B -> Is 5 < 3? No. So B stays 3.
    # Result: A=3, B=3. WRONG. B should be 5.
    #
    # Correct logic:
    # We need to set B to the maximum.
    # If A > B, B = A.
    # If A <= B, B = B.
    # 
    # Alternative:
    # cmpq A, B
    # movq B, RAX   # RAX = B
    # cmovgq RAX, A # If A > B, A = B (Min)
    # cmovgeq A, B  # If A >= B (original), B = A (Max). 
    #               # If A > B, A>=B is true. B = A_original.
    #               # If A < B, A>=B is false. B stays B.
    #               # If A == B, A>=B is true. B = A. (Same value)
    #
    # Let's verify this sequence:
    # A=5, B=3.
    # 1. cmp 5, 3.
    # 2. RAX = 3.
    # 3. cmovg RAX, A. 5>3 is true. A = 3.
    # 4. cmovge A, B. 5>=3 is true. B = 5.
    # Result: A=3, B=5. Correct.
    #
    # A=3, B=5.
    # 1. cmp 3, 5.
    # 2. RAX = 5.
    # 3. cmovg RAX, A. 3>5 is false. A = 3.
    # 4. cmovge A, B. 3>=5 is false. B = 5.
    # Result: A=3, B=5. Correct.
    #
    # So the pattern is:
    # cmpq  %reg1, %reg2
    # movq  %reg2, %rax
    # cmovgq %rax, %reg1
    # cmovgeq %reg1, %reg2
    # 
    # This uses %rax. We can do this for all 19 comparators.

    # Comparator 0: (0, 1) -> r12, r13
    cmpq    %r12, %r13
    movq    %r13, %rax
    cmovgq  %rax, %r12
    cmovgeq %r12, %r13

    # Comparator 1: (2, 3) -> r14, r15
    cmpq    %r14, %r15
    movq    %r15, %rax
    cmovgq  %rax, %r14
    cmovgeq %r14, %r15

    # Comparator 2: (4, 5) -> r8, r9
    cmpq    %r8, %r9
    movq    %r9, %rax
    cmovgq  %rax, %r8
    cmovgeq %r8, %r9

    # Comparator 3: (6, 7) -> r10, r11
    cmpq    %r10, %r11
    movq    %r11, %rax
    cmovgq  %rax, %r10
    cmovgeq %r10, %r11

    # Comparator 4: (0, 2) -> r12, r14
    cmpq    %r12, %r14
    movq    %r14, %rax
    cmovgq  %rax, %r12
    cmovgeq %r12, %r14

    # Comparator 5: (1, 3) -> r13, r15
    cmpq    %r13, %r15
    movq    %r15, %rax
    cmovgq  %rax, %r13
    cmovgeq %r13, %r15

    # Comparator 6: (4, 6) -> r8, r10
    cmpq    %r8, %r10
    movq    %r10, %rax
    cmovgq  %rax, %r8
    cmovgeq %r8, %r10

    # Comparator 7: (5, 7) -> r9, r11
    cmpq    %r9, %r11
    movq    %r11, %rax
    cmovgq  %rax, %r9
    cmovgeq %r9, %r11

    # Comparator 8: (1, 2) -> r13, r14
    cmpq    %r13, %r14
    movq    %r14, %rax
    cmovgq  %rax, %r13
    cmovgeq %r13, %r14

    # Comparator 9: (5, 6) -> r9, r10
    cmpq    %r9, %r10
    movq    %r10, %rax
    cmovgq  %rax, %r9
    cmovgeq %r9, %r10

    # Comparator 10: (0, 4) -> r12, r8
    cmpq    %r12, %r8
    movq    %r8, %rax
    cmovgq  %rax, %r12
    cmovgeq %r12, %r8

    # Comparator 11: (3, 7) -> r15, r11
    cmpq    %r15, %r11
    movq    %r11, %rax
    cmovgq  %rax, %r15
    cmovgeq %r15, %r11

    # Comparator 12: (1, 5) -> r13, r9
    cmpq    %r13, %r9
    movq    %r9, %rax
    cmovgq  %rax, %r13
    cmovgeq %r13, %r9

    # Comparator 13: (2, 6) -> r14, r10
    cmpq    %r14, %r10
    movq    %r10, %rax
    cmovgq  %rax, %r14
    cmovgeq %r14, %r10

    # Comparator 14: (1, 4) -> r13, r8
    cmpq    %r13, %r8
    movq    %r8, %rax
    cmovgq  %rax, %r13
    cmovgeq %r13, %r8

    # Comparator 15: (3, 6) -> r15, r10
    cmpq    %r15, %r10
    movq    %r10, %rax
    cmovgq  %rax, %r15
    cmovgeq %r15, %r10

    # Comparator 16: (2, 4) -> r14, r8
    cmpq    %r14, %r8
    movq    %r8, %rax
    cmovgq  %rax, %r14
    cmovgeq %r14, %r8

    # Comparator 17: (3, 5) -> r15, r9
    cmpq    %r15, %r9
    movq    %r9, %rax
    cmovgq  %rax, %r15
    cmovgeq %r15, %r9

    # Comparator 18: (3, 4) -> r15, r8
    cmpq    %r15, %r8
    movq    %r8, %rax
    cmovgq  %rax, %r15
    cmovgeq %r15, %r8

    # Store back
    movq    %r12, (%rdx)
    movq    %r13, 8(%rdx)
    movq    %r14, 16(%rdx)
    movq    %r15, 24(%rdx)
    movq    %r8, 32(%rdx)
    movq    %r9, 40(%rdx)
    movq    %r10, 48(%rdx)
    movq    %r11, 56(%rdx)

    # Next block
    addq    $64, %rdx
    decq    %rcx
    jnz     .Lsort8_loop

.Lsort8_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
