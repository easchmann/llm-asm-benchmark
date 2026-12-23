.text
.globl sort8
.type sort8, @function

sort8:
    # n is in %rdi, a is in %rsi
    # Save callee-saved registers we'll use: rbx, r12, r13, r14, r15
    # We'll use r8-r15 for the 8 values, so we need to save r12-r15
    # Actually, let's use a different approach. Let me think about register usage.
    
    # We need 8 registers to hold the 8 values. In x86-64, we have:
    # General purpose: rax, rcx, rdx, rbx, rsp, rbp, rsi, rdi, r8-r15
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
    # Callee-saved: rbx, rbp, r12-r15
    
    # Since we can't use rsi/rdi (they hold args), and rsp/rbp are stack,
    # we have rax, rcx, rdx, r8-r15 available. That's 12 registers.
    # We need 8 for values, plus a few for pointers/counts.
    # Let's use r8-r15 for the 8 values (we must save r12-r15).
    # Use rax for group count, rdx for pointer to current group.
    
    # Save callee-saved registers: rbx, r12, r13, r14, r15
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rax        # %rax = n
    sarq    $3, %rax          # %rax = n/8 = number of groups
    movq    %rsi, %rdx        # %rdx = pointer to array

    testq   %rax, %rax
    je      .Ldone

    movq    %rax, %rcx        # %rcx = group counter
    movq    %rdx, %rbx        # %rbx = pointer to current group

.Lloop_group:
    # Load 8 longs into r8-r15
    movq    0(%rbx),  %r8
    movq    8(%rbx),  %r9
    movq    16(%rbx), %r10
    movq    24(%rbx), %r11
    movq    32(%rbx), %r12
    movq    40(%rbx), %r13
    movq    48(%rbx), %r14
    movq    56(%rbx), %r15

    # Sorting network for 8 elements (19 comparators).
    # Each comparator (i,j) means: if val[i] > val[j], swap them.
    # Using cmp + cmov sequence for each swap.
    
    # Phase 1: (0,1) (2,3) (4,5) (6,7)
    # (r8, r9)
    cmpq    %r9, %r8
    movq    %r8, %rax
    cmovge  %r9, %r8      # if r8 >= r9, r8 = r9 (min)
    cmovge  %r8, %r9      # if original r8 >= r9, r9 = original r8 (max)
    # Wait, the cmovge uses the condition from the last cmp. After cmp %r9, %r8:
    # CF is set if r8 < r9 (unsigned), but for signed we look at SF, OF, etc.
    # For signed comparison: if r8 > r9, then we want to swap.
    # cmp %r9, %r8 sets flags as if r8 - r9.
    # If r8 > r9, then r8 - r9 > 0, so SF=OF (no sign change from negative to positive or vice versa in a way that indicates negative result).
    # Actually, for signed: greater means (SF != OF). Let's use cmovg for "greater than".
    # If r8 > r9 (signed), swap: r8 gets r9, r9 gets r8.
    # We need: if r8 > r9, then new_r8 = r9, new_r9 = r8.
    # Let's save r8 first.
    
    # Let me redo this more carefully.
    
    # For comparator (i,j): if val[i] > val[j], swap.
    # Save val[i] in temp, then:
    #   val[i] = val[j]  (always, then conditional restore)
    #   Actually simpler:
    #   cmp val[j], val[i]   ; sets flags based on val[i] - val[j]
    #   if val[i] > val[j] (cmovg): swap
    #   We can do:
    #   movq val[i], temp
    #   cmovg val[j], val[i]   ; if val[i] > val[j], val[i] = val[j]
    #   cmovg temp, val[j]     ; if val[i] > val[j] (original), val[j] = temp (original val[i])
    
    # Let me use this pattern. I'll use %rax as the temp register.
    
    # Phase 1: (0,1) (2,3) (4,5) (6,7)
    # (r8, r9): if r8 > r9, swap
    cmpq    %r9, %r8
    movq    %r8, %rax
    cmovg   %r9, %r8
    cmovg   %rax, %r9

    # (r10, r11)
    cmpq    %r11, %r10
    movq    %r10, %rax
    cmovg   %r11, %r10
    cmovg   %rax, %r11

    # (r12, r13)
    cmpq    %r13, %r12
    movq    %r12, %rax
    cmovg   %r13, %r12
    cmovg   %rax, %r13

    # (r14, r15)
    cmpq    %r15, %r14
    movq    %r14, %rax
    cmovg   %r15, %r14
    cmovg   %rax, %r15

    # Phase 2: (0,2) (1,3) (4,6) (5,7)
    # (r8, r10)
    cmpq    %r10, %r8
    movq    %r8, %rax
    cmovg   %r10, %r8
    cmovg   %rax, %r10

    # (r9, r11)
    cmpq    %r11, %r9
    movq    %r9, %rax
    cmovg   %r11, %r9
    cmovg   %rax, %r11

    # (r12, r14)
    cmpq    %r14, %r12
    movq    %r12, %rax
    cmovg   %r14, %r12
    cmovg   %rax, %r14

    # (r13, r15)
    cmpq    %r15, %r13
    movq    %r13, %rax
    cmovg   %r15, %r13
    cmovg   %rax, %r15

    # Phase 3: (0,4) (1,5) (2,6) (3,7)
    # (r8, r12)
    cmpq    %r12, %r8
    movq    %r8, %rax
    cmovg   %r12, %r8
    cmovg   %rax, %r12

    # (r9, r13)
    cmpq    %r13, %r9
    movq    %r9, %rax
    cmovg   %r13, %r9
    cmovg   %rax, %r13

    # (r10, r14)
    cmpq    %r14, %r10
    movq    %r10, %rax
    cmovg   %r14, %r10
    cmovg   %rax, %r14

    # (r11, r15)
    cmpq    %r15, %r11
    movq    %r11, %rax
    cmovg   %r15, %r11
    cmovg   %rax, %r15

    # Phase 4: (1,4) (2,5) (3,6)
    # (r9, r12)
    cmpq    %r12, %r9
    movq    %r9, %rax
    cmovg   %r12, %r9
    cmovg   %rax, %r12

    # (r10, r13)
    cmpq    %r13, %r10
    movq    %r10, %rax
    cmovg   %r13, %r10
    cmovg   %rax, %r13

    # (r11, r14)
    cmpq    %r14, %r11
    movq    %r11, %rax
    cmovg   %r14, %r11
    cmovg   %rax, %r14

    # Phase 5: (1,2) (4,5)
    # (r9, r10)
    cmpq    %r10, %r9
    movq    %r9, %rax
    cmovg   %r10, %r9
    cmovg   %rax, %r10

    # (r12, r13)
    cmpq    %r13, %r12
    movq    %r12, %rax
    cmovg   %r13, %r12
    cmovg   %rax, %r13

    # Phase 6: (2,4)
    # (r10, r12)
    cmpq    %r12, %r10
    movq    %r10, %rax
    cmovg   %r12, %r10
    cmovg   %rax, %r12

    # Phase 7: (3,4)
    # (r11, r12)
    cmpq    %r12, %r11
    movq    %r11, %rax
    cmovg   %r12, %r11
    cmovg   %rax, %r12

    # Store back
    movq    %r8,  0(%rbx)
    movq    %r9,  8(%rbx)
    movq    %r10, 16(%rbx)
    movq    %r11, 24(%rbx)
    movq    %r12, 32(%rbx)
    movq    %r13, 40(%rbx)
    movq    %r14, 48(%rbx)
    movq    %r15, 56(%rbx)

    # Next group
    addq    $64, %rbx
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
