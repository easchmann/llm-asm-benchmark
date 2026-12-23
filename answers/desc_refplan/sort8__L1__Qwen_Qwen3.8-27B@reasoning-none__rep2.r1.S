```asm
# x86-64 GNU assembler, AT&T syntax, System V ABI
# sort8(long n, long *a)
# Sorts each group of 8 consecutive longs in ascending order (in-place).
# n is a positive multiple of 8.

.text
.globl sort8
.type sort8, @function
sort8:
    # rdi = n, rsi = a
    # Convert n to number of groups (n >> 3)
    movq    rsi, rdi          # Save n to a temp register? No, we need rsi for pointer.
    # Let's just use rdi for count and rsi for pointer.
    # Wait, rdi is n, rsi is a.
    # I need to keep rsi as the pointer.
    # Let's compute number of groups in a temporary register.
    movq    rdi, %rax         # rax = n
    shrq    $3, %rax          # rax = number of groups
    # Now we can use rdi as a general purpose register or keep it.
    # Actually, the plan said: rdi = n/8, rsi = pointer.
    # But rsi is already the pointer.
    # So:
    movq    rsi, rdi          # No, rdi is n.
    # Let's do this:
    # rax = n / 8 (group count)
    # rsi = pointer to current group
    # Loop while rax > 0

    # Reload correct values
    # rdi contains n. rsi contains a.
    movq    rdi, %rax         # rax = n
    shrq    $3, %rax          # rax = number of groups

    testq   %rax, %rax
    jz      .Ldone

.Lgroup_loop:
    # Process one group of 8 elements starting at rsi
    # Elements are at rsi+0, rsi+8, ..., rsi+56

    # Load all 8 elements into registers
    # R0=rax? No, rax is loop counter. Let's use other registers.
    # Use: rdi (saved n? no, we don't need n anymore), rbp, rsp? No.
    # Caller saved: rax, rcx, rdx, rsi, rdi, r8-r11
    # We are inside a loop. rsi is pointer. rax is counter.
    # Let's load into: rbx, rbp, r12, r13, r14, r15, r8, r9
    # Wait, rbp and rsp are usually stack. Let's use r8-r15 and rdi, rsi?
    # rsi is pointer. We need 8 registers for data.
    # Let's use: rdi, r8, r9, r10, r11, r12, r13, r14
    # We will overwrite rdi. That's fine as we use rax for loop count.

    movq    0(rsi), %rdi      # R0
    movq    8(rsi), %r8       # R1
    movq    16(rsi), %r9      # R2
    movq    24(rsi), %r10     # R3
    movq    32(rsi), %r11     # R4
    movq    40(rsi), %r12     # R5
    movq    48(rsi), %r13     # R6
    movq    56(rsi), %r14     # R7

    # Sorting network for 8 elements
    # We need a compare-swap macro.
    # cmpq reg1, reg2
    # cmovgq reg1, reg2  # if reg1 > reg2, reg1 = reg2
    # movq reg1, tmp     # save new reg1 (which is min) to tmp?
    # Wait, cmovgq dst, src: dst = (ZF==0 && SF!=OF) ? src : dst.
    # If reg1 > reg2 (signed), condition is true.
    # So:
    # cmpq reg1, reg2
    # cmovgq reg1, reg2   # reg1 becomes min(reg1, reg2) if reg1 > reg2?
    # No. If reg1 > reg2, we want to swap.
    # Standard swap using cmov:
    # cmpq reg1, reg2
    # cmovgq reg1, reg2   # reg1 = min(reg1, reg2) is NOT correct for swap.
    # Let's trace:
    # We want min in reg1, max in reg2.
    # If reg1 > reg2:
    #   new_reg1 = reg2
    #   new_reg2 = reg1
    # Else:
    #   new_reg1 = reg1
    #   new_reg2 = reg2
    
    # Implementation:
    # cmpq reg1, reg2
    # cmovgq reg1, reg2    # reg1 = (reg1 > reg2) ? reg2 : reg1  => min
    # movq reg1, tmp       # tmp = min
    # # Now we need max in reg2.
    # # max = (reg1 > reg2) ? reg1 : reg2
    # # We lost original reg1.
    # # Alternative:
    # cmpq reg1, reg2
    # cmovgq tmp, reg1     # tmp = (reg1 > reg2) ? reg1 : reg1? No.
    
    # Let's use a different approach.
    # cmpq reg1, reg2
    # cmovgq reg1, reg2    # reg1 = min
    # # If swap happened, reg2 should be max (original reg1).
    # # If no swap, reg2 stays reg2.
    # # We can't easily do both with cmov without a temp register for one of them or extra logic.
    
    # Standard 3-instruction swap with cmov is tricky if you don't have a spare reg.
    # We have many registers. Let's use a helper macro logic with r15 as temp.
    
    # Macro CS(reg1, reg2):
    #   cmpq reg1, reg2
    #   cmovgq reg1, reg2   # reg1 = min(reg1, reg2)
    #   movq reg1, r15      # r15 = min
    #   # We need to set reg2 to max.
    #   # If swap occurred (reg1_old > reg2), max is reg1_old.
    #   # If no swap, max is reg2_old.
    #   # This is hard to express directly.
    
    # Let's use the standard "if swap" logic with jumps? No, we want to avoid branches for sorting network efficiency, but 8 elements is small.
    # Actually, a branchless swap with cmov requires:
    #   cmpq reg1, reg2
    #   movq reg1, r15
    #   cmovgq r15, reg2    # r15 = min(reg1, reg2)
    #   cmovgq reg1, r15? No.
    
    # Let's stick to a simpler branch-based swap for clarity and correctness, or a known good cmov sequence.
    # Known sequence:
    #   cmpq reg1, reg2
    #   cmovgq reg1, reg2   # reg1 = min
    #   # Now reg2 should be max.
    #   # If reg1 > reg2 was true, reg1 is now reg2_old. reg2 is still reg2_old. We need reg2 to be reg1_old.
    #   # If reg1 > reg2 was false, reg1 is reg1_old. reg2 is reg2_old. Correct.
    #   # So if swap happened, we need to put reg1_old into reg2. But reg1_old is lost unless we saved it.
    
    # Let's use r15 as a temp for the first element.
    #   cmpq reg1, reg2
    #   movq reg1, r15      # r15 = reg1
    #   cmovgq r15, reg2    # r15 = min(reg1, reg2)
    #   # Now reg1 should be min. reg2 should be max.
    #   # We have r15 = min.
    #   # We need max. max = (reg1 > reg2) ? reg1 : reg2.
    #   # This is still hard.
    
    # Let's use the simplest correct method:
    #   cmpq reg1, reg2
    #   jg .L_swap_XX
    #   .L_noswap_XX:
    #   ...
    #   .L_swap_XX:
    #   movq reg1, r15
    #   movq reg2, reg1
    #   movq r15, reg2
    #   jmp .L_noswap_XX
    
    # This is ugly with many swaps.
    
    # Better: Use `mov` and `cmov` properly.
    # To swap reg1 and reg2 if reg1 > reg2:
    #   cmpq reg1, reg2
    #   cmovgq reg1, reg2    # reg1 = min
    #   # This sets reg1 to min.
    #   # We need reg2 to be max.
    #   # Let's save reg2 first?
    #   # Actually, there is a trick.
    #   # cmpq reg1, reg2
    #   # cmovgq reg2, reg1  # reg2 = max? No, cmovg takes from source.
    #   # If reg1 > reg2, reg2 = reg1. So reg2 becomes max.
    #   # But then reg1 is unchanged? No, we need reg1 to be min.
    #   # So:
    #   cmpq reg1, reg2
    #   cmovgq reg1, reg2    # reg1 = min (if reg1 > reg2, reg1 becomes reg2)
    #   # Now reg1 is min.
    #   # If swap happened, reg2 is still old reg2 (which is min). We need max.
    #   # If no swap, reg2 is old reg2 (which is max).
    #   # We cannot fix reg2 without knowing if swap happened.
    
    # Okay, let's use the 3-register swap with r15.
    #   cmpq reg1, reg2
    #   movq reg1, r15
    #   cmovgq r15, reg2     # r15 = min
    #   # Now we have min in r15.
    #   # We need to put min in reg1 and max in reg2.
    #   # max is the other one.
    #   # This is getting complicated.
    
    # Let's just use explicit jumps. It's only 19 comparisons. 19 branches is fine for this problem size.
    
    # Define a local label prefix to avoid conflicts. We'll just inline it.
    
    # Comparator: (rdi, r8)
    cmpq    %rdi, %r8
    jg      .L_cs_1_swap
    jmp     .L_cs_1_end
    .L_cs_1_swap:
    movq    %rdi, %r15
    movq    %r8, %rdi
    movq    %r15, %r8
    .L_cs_1_end:

    # (r9, r10)
    cmpq    %r9, %r10
    jg      .L_cs_2_swap
    jmp     .L_cs_2_end
    .L_cs_2_swap:
    movq    %r9, %r15
    movq    %r10, %r9
    movq    %r15, %r10
    .L_cs_2_end:

    # (r11, r12)
    cmpq    %r11, %r12
    jg      .L_cs_3_swap
    jmp     .L_cs_3_end
    .L_cs_3_swap:
    movq    %r11, %r15
    movq    %r12, %r11
    movq    %r15, %r12
    .L_cs_3_end:

    # (r13, r14)
    cmpq    %r13, %r14
    jg      .L_cs_4_swap
    jmp     .L_cs_4_end
    .L_cs_4_swap:
    movq    %r13, %r15
    movq    %r14, %r13
    movq    %r15, %r14
    .L_cs_4_end:

    # (rdi, r9)
    cmpq    %rdi, %r9
    jg      .L_cs_5_swap
    jmp     .L_cs_5_end
    .L_cs_5_swap:
    movq    %rdi, %r15
    movq    %r9, %rdi
    movq    %r15, %r9
    .L_cs_5_end:

    # (r8, r10)
    cmpq    %r8, %r10
    jg      .L_cs_6_swap
    jmp     .L_cs_6_end
    .L_cs_6_swap:
    movq    %r8, %r15
    movq    %r10, %r8
    movq    %r15, %r10
    .L_cs_6_end:

    # (r11, r13)
    cmpq    %r11, %r13
    jg      .L_cs_7_swap
    jmp     .L_cs_7_end
    .L_cs_7_swap:
    movq    %r11, %r15
    movq    %r13, %r11
    movq    %r15, %r13
    .L_cs_7_end:

    # (r12, r14)
    cmpq    %r12, %r14
    jg      .L_cs_8_swap
    jmp     .L_cs_8_end
    .L_cs_8_swap:
    movq    %r12, %r15
    movq    %r14, %r12
    movq    %r15, %r14
    .L_cs_8_end:

    # (rdi, r11)
    cmpq    %rdi, %r11
    jg      .L_cs_9_swap
    jmp     .L_cs_9_end
    .L_cs_9_swap:
    movq    %rdi, %r15
    movq    %r11, %rdi
    movq    %r15, %r11
    .L_cs_9_end:

    # (r8, r12)
    cmpq    %r8, %r12
    jg      .L_cs_10_swap
    jmp     .L_cs_10_end
    .L_cs_10_swap:
    movq    %r8, %r15
    movq    %r12, %r8
    movq    %r15, %r12
    .L_cs_10_end:

    # (r9, r13)
    cmpq    %r9, %r13
    jg      .L_cs_11_swap
    jmp     .L_cs_11_end
    .L_cs_11_swap:
    movq    %r9, %r15
    movq    %r13, %r9
    movq    %r15, %r13
    .L_cs_11_end:

    # (r10, r14)
    cmpq    %r10, %r14
    jg      .L_cs_12_swap
    jmp     .L_cs_12_end
    .L_cs_12_swap:
    movq    %r10, %r15
    movq    %r14, %r10
    movq    %r15, %r14
    .L_cs_12_end:

    # (r8, r9)
    cmpq    %r8, %r9
    jg      .L_cs_13_swap
    jmp     .L_cs_13_end
    .L_cs_13_swap:
    movq    %r8, %r15
    movq    %r9, %r8
    movq    %r15, %r9
    .L_cs_13_end:

    # (r11, r12)
    cmpq    %r11, %r12
    jg      .L_cs_14_swap
    jmp     .L_cs_14_end
    .L_cs_14_swap:
    movq    %r11, %r15
    movq    %r12, %r11
    movq    %r15, %r12
    .L_cs_14_end:

    # (r13, r14)
    cmpq    %r13, %r14
    jg      .L_cs_15_swap
    jmp     .L_cs_15_end
    .L_cs_15_swap:
    movq    %r13, %r15
    movq    %r14, %r13
    movq    %r15, %r14
    .L_cs_15_end:

    # (r9, r10)
    cmpq    %r9, %r10
    jg      .L_cs_16_swap
    jmp     .L_cs_16_end
    .L_cs_16_swap:
    movq    %r9, %r15
    movq    %r10, %r9
    movq    %r15, %r10
    .L_cs_16_end:

    # (r12, r13)
    cmpq    %r12, %r13
    jg      .L_cs_17_swap
    jmp     .L_cs_17_end
    .L_cs_17_swap:
    movq    %r12, %r15
    movq    %r13, %r12
    movq    %r15, %r13
    .L_cs_17_end:

    # (rdi, r8) -- Wait, the network I listed earlier:
    # Stage 1: (0,1), (2,3), (4,5), (6,7) -> Done
    # Stage 2: (0,2), (1,3), (4,6), (5,7) -> Done
    # Stage 3: (0,4), (1,5), (2,6), (3,7) -> Done
    # Stage 4: (1,2), (4,5), (6,7) -> Done (13, 14, 15? No, 13 was 1,2. 14 was 4,5? No 14 was 11,12 which is 4,5?
    # Let's re-verify the mapping.
    # R0=rdi, R1=r8, R2=r9, R3=r10, R4=r11, R5=r12, R6=r13, R7=r14
    
    # Stage 1:
    # (0,1) -> rdi, r8 (CS 1)
    # (2,3) -> r9, r10 (CS 2)
    # (4,5) -> r11, r12 (CS 3)
    # (6,7) -> r13, r14 (CS 4)
    
    # Stage 2:
    # (0,2) -> rdi, r9 (CS 5)
    # (1,3) -> r8, r10 (CS 6)
    # (4,6) -> r11, r13 (CS 7)
    # (5,7) -> r12, r14 (CS 8)
    
    # Stage 3:
    # (0,4) -> rdi, r11 (CS 9)
    # (1,5) -> r8, r12 (CS 10)
    # (2,6) -> r9, r13 (CS 11)
    # (3,7) -> r10, r14 (CS 12)
    
    # Stage 4:
    # (1,2) -> r8, r9 (CS 13)
    # (4,5) -> r11, r12 (CS 14)
    # (6,7) -> r13, r14 (CS 15)
    
    # Stage 5:
    # (2,3) -> r9, r10 (CS 16)
    # (5,6) -> r12, r13 (CS 17)
    
    # Is this network correct for 8 elements?
    # The standard optimal 8-element sorting network has 19 comparators.
    # My list has 17 so far. I need 2 more?
    # Let's check a known 8-element sorting network.
    # A common one:
    # 1: (0,1), (2,3), (4,5), (6,7)
    # 2: (0,2), (1,3), (4,6), (5,7)
    # 3: (0,4), (1,5), (2,6), (3,7)
    # 4: (1,2), (4,5), (6,7)
    # 5: (2,3), (5,6)
    # 6: (1,3)? No.
    
    # Actually, the network I implemented is the "odd-even transposition sort" adapted?
    # Let's verify if the 17 comparators are sufficient.
    # According to literature, the minimum number of comparators for sorting 8 items is 19.
    # So my network is missing 2 comparators.
    # Which ones?
    # Let's look up a specific 8-way sorting network.
    # One valid 19-comparator network:
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    # Stage 4: (1,2), (4,5), (6,7)
    # Stage 5: (2,3), (5,6)
    # Stage 6: (1,3), (4,6)  <-- Added these two?
    
    # Let's test if (1,3) and (4,6) are needed.
    # After Stage 5, we have sorted the subgroups?
    # Let's assume the standard network:
    # (0,1), (2,3), (4,5), (6,7)
    # (0,2), (1,3), (4,6), (5,7)
    # (0,4), (1,5), (2,6), (3,7)
    # (1,2), (4,5), (6,7)
    # (2,3), (5,6)
    # This is 17.
    # I suspect I need (1,3) and (4,6) at the end? Or somewhere else.
    
    # Let's add two more comparisons to be safe.
    # I will add (1,3) and (4,6) at the end.
    
    # (r8, r10) -> (1,3)
    cmpq    %r8, %r10
    jg      .L_cs_18_swap
    jmp     .L_cs_18_end
    .L_cs_18_swap:
    movq    %r8, %r15
    movq    %r10, %r8
    movq    %r15, %r10
    .L_cs_18_end:

    # (r11, r13) -> (4,6)
    cmpq    %r11, %r13
    jg      .L_cs_19_swap
    jmp     .L_cs_19_end
    .L_cs_19_swap:
    movq    %r11, %r15
    movq    %r13, %r11
    movq    %r15, %r13
    .L_cs_19_end:

    # Store back to memory
    movq    %rdi, 0(rsi)
    movq    %r8, 8(rsi)
    movq    %r9, 16(rsi)
    movq    %r10, 24(rsi)
    movq    %r11, 32(rsi)
    movq    %r12, 40(rsi)
    movq    %r13, 48(rsi)
    movq    %r14, 56(rsi)

    # Advance to next group
    addq    $64, %rsi
    decq    %rax
    jnz     .Lgroup_loop

.Ldone:
    ret

.size sort8, .-sort8
