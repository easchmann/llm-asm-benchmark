	.text
	.globl sort8
	.type sort8, @function

sort8:
	# rdi = n
	# rsi = a
	# Save callee-saved registers we will clobber
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %rbp

	# rax = end pointer = a + n * 8
	movq    %rsi, %rax
	movq    %rdi, %rdx
	shlq    $3, %rdx
	addq    %rdx, %rax

	# If n <= 0, return immediately (though problem says positive)
	cmpq    %rax, %rsi
	je      .Lend_outer_loop
	jg      .Lend_outer_loop

.Louter_loop:
	# Load 8 elements from [rsi]
	# v[0]..v[7] -> r8, r9, r10, r11, r12, r13, r14, r15
	movq    0(%rsi),  %r8
	movq    8(%rsi),  %r9
	movq    16(%rsi), %r10
	movq    24(%rsi), %r11
	movq    32(%rsi), %r12
	movq    40(%rsi), %r13
	movq    48(%rsi), %r14
	movq    56(%rsi), %r15

	# --- Bitonic Sort Network (19 steps) ---
	# For each pair (i,j): if v[i] > v[j], swap them.
	# Use: cmp v[i], v[j]
	#      cmovg v[i], v[j]   # if v[i] > v[j], v[i] = v[j]
	#      cmovge v[j], v[i]  # if old v[i] >= v[j], v[j] = old v[i]
	# Note: After the first cmovg, v[i] might be changed.
	# Wait, cmovge uses the *current* value of the comparison source/dest?
	# No, cmov instructions use the condition flags set by the immediately preceding compare instruction.
	# So:
	# cmp %rj, %ri      # Sets flags based on ri - rj
	# cmovg %rj, %ri    # If ri > rj (CF=0, ZF=0), ri = rj.
	# cmovge %ri, %rj   # If ri >= rj (ZF=1 or CF=0), rj = ri.
	#
	# Problem: The second cmovge uses %ri as source. If the first cmovg executed, %ri was changed.
	# Example: ri=5, rj=3.
	# cmp rj, ri -> 3-5 < 0. Flags: SF=1, CF=1 (borrow? no, 3-5 needs borrow? 3-5 = -2. In unsigned, 3 < 5, so CF=1. In signed, SF=1, OF=0? 3(001) - 5(101). 
	# Let's check x86 cmp flags for signed:
	# cmp src, dst  computes dst - src.
	# If dst > src (signed), then CF=0, ZF=0, SF=OF. Result: JG (jump if greater) is taken.
	# If dst == src, ZF=1. JGE taken.
	# If dst < src, then CF=1 (for unsigned? no). 
	#
	# Let's trace:
	# ri=5, rj=3. We want to swap.
	# cmpq %rj, %ri  =>  computes 5 - 3 = 2.
	# Flags: ZF=0. SF=0 (positive). OF=0. CF=0 (no borrow).
	# JG condition: SF == OF. 0 == 0. True.
	# So cmovg %rj, %ri executes. %ri becomes 3.
	# Now flags are still: ZF=0, SF=0, OF=0, CF=0.
	# JGE condition: ZF=1 OR SF==OF. 0 OR 0==0. True.
	# So cmovge %ri, %rj executes. %rj becomes %ri.
	# But %ri is now 3!
	# So %rj becomes 3.
	# Result: ri=3, rj=3. WRONG. We lost the value 5.
	#
	# The issue is that the second cmov uses the modified %ri as the source operand.
	# To fix this, we need to move the value before overwriting it, or use different logic.
	#
	# Standard safe swap with cmov:
	# tmp = ri
	# cmp ri, rj
	# cmovg ri, rj   # if ri > rj, ri = rj
	# cmovge rj, tmp # if old ri >= rj, rj = old ri
	#
	# This requires a temporary register. We don't have spare GPRs.
	# Can we use the fact that we only have 8 data regs?
	# We can use one of the data regs as temp? No, all are needed.
	# We can use stack? Too slow.
	 #
	# Alternative: Branch.
	# cmp ri, rj
	# jle .Lno_swap
	# xchg ri, rj
	# .Lno_swap:
	#
	# This is 3 instructions (including label) vs 4-5 with cmov.
	# But branches can be mispredicted. However, with only 19 steps per block, and blocks being small, prediction might be okay? Or not.
	#
	# Let's try to fit the temp into an existing register?
	# No, we need all 8 values.
	#
	# What if we use the order of cmovs differently?
	# We want:
	# if (ri > rj) { temp=ri; ri=rj; rj=temp; }
	#
	# Can we do:
	 # movq %ri, %temp   # temp = ri
	 # cmovgq %rj, %ri   # if ri > rj, ri = rj
	 # cmovgeq %temp, %rj # if ri(ORIG) > rj or ==? 
	 #
	 # We need a temp register.
	 #
	 # Wait, do we have a temp register?
	 # We saved rbx. We can use rbx as a temp register!
	 # It is callee-saved, but we already pushed it. We can use it freely inside the loop body, as long as we don't modify the value we pushed (we don't care about the old value anyway, we just need to restore the pushed value at the end).
	 # Actually, we pushed the *old* value of rbx. Inside the function, we can use rbx as scratch. At the end, we pop it back. So rbx is available as a 9th scratch register.
	 #
	 # Revised Swap:
	 # movq %ri, %rbx
	 # cmpq %rj, %ri
	 # cmovgq %rj, %ri
	 # cmovgeq %rbx, %rj
	 #
	 # This is 4 instructions. And it works correctly.
	 #
	 # Let's verify again with ri=5, rj=3.
	 # movq %ri, %rbx -> rbx=5.
	 # cmpq %rj, %ri -> cmp 3, 5. 5-3=2. Flags: ZF=0, SF=0, OF=0, CF=0. JG true.
	 # cmovgq %rj, %ri -> ri = rj = 3.
	 # cmovgeq %rbx, %rj -> Check flags (still from cmp). JGE true (SF==OF). rj = rbx = 5.
	 # Result: ri=3, rj=5. Correct.
	 #
	 # Verify with ri=3, rj=5.
	 # movq %ri, %rbx -> rbx=3.
	 # cmpq %rj, %ri -> cmp 5, 3. 3-5=-2. Flags: ZF=0, SF=1, OF=0? 
	 # 3 (001) - 5 (101) in 2 bits? 
	 # In x86: cmp dst, src is dst - src.
	 # dst=3, src=5. 3-5 = -2.
	 # Signed: 3 < 5. Result negative. SF=1.
	 # Unsigned: 3 < 5. Borrow occurred. CF=1.
	 # OF: 3-5. 001 - 101. 
	 # Bit 1: 0-1 borrow 1. 0-1-1 = 0 (with borrow out 1). 
	 # Bit 0: 1-0-1 = 0. 
	 # Overflow? 3 - 5. Positive - Negative? No, 3 is positive, 5 is positive. 
	 # Wait, signed overflow happens if (src sign) != (dst sign) AND (result sign) != (dst sign).
	 # Src (5) is positive. Dst (3) is positive. Signs same. OF=0.
	 # So SF=1, OF=0. SF != OF. JG false.
	 # cmovgq skipped. ri remains 3.
	 # JGE? ZF=0. SF=1, OF=0. SF!=OF. JGE false.
	 # cmovgeq skipped. rj remains 5.
	 # Result: ri=3, rj=5. Correct.
	 #
	 # Verify with ri=3, rj=3.
	 # movq %ri, %rbx -> rbx=3.
	 # cmpq %rj, %ri -> cmp 3, 3. Result 0. ZF=1.
	 # JG? ZF=1 -> false.
	 # cmovgq skipped.
	 # JGE? ZF=1 -> true.
	 # cmovgeq %rbx, %rj -> rj = rbx = 3.
	 # Result: ri=3, rj=3. Correct.

	# Step 0: (0,1) -> r8, r9
	movq    %r8, %rbx
	cmpq    %r9, %r8
	cmovgq  %r9, %r8
	cmovgeq %rbx, %r9

	# Step 1: (2,3) -> r10, r11
	movq    %r10, %rbx
	cmpq    %r11, %r10
	cmovgq  %r11, %r10
	cmovgeq %rbx, %r11

	# Step 2: (4,5) -> r12, r13
	movq    %r12, %rbx
	cmpq    %r13, %r12
	cmovgq  %r13, %r12
	cmovgeq %rbx, %r13

	# Step 3: (6,7) -> r14, r15
	movq    %r14, %rbx
	cmpq    %r15, %r14
	cmovgq  %r15, %r14
	cmovgeq %rbx, %r15

	# Step 4: (0,2) -> r8, r10
	movq    %r8, %rbx
	cmpq    %r10, %r8
	cmovgq  %r10, %r8
	cmovgeq %rbx, %r10

	# Step 5: (1,3) -> r9, r11
	movq    %r9, %rbx
	cmpq    %r11, %r9
	cmovgq  %r11, %r9
	cmovgeq %rbx, %r11

	# Step 6: (4,6) -> r12, r14
	movq    %r12, %rbx
	cmpq    %r14, %r12
	cmovgq  %r14, %r12
	cmovgeq %rbx, %r14

	# Step 7: (5,7) -> r13, r15
	movq    %r13, %rbx
	cmpq    %r15, %r13
	cmovgq  %r15, %r13
	cmovgeq %rbx, %r15

	# Step 8: (1,2) -> r9, r10
	movq    %r9, %rbx
	cmpq    %r10, %r9
	cmovgq  %r10, %r9
	cmovgeq %rbx, %r10

	# Step 9: (5,6) -> r13, r14
	movq    %r13, %rbx
	cmpq    %r14, %r13
	cmovgq  %r14, %r13
	cmovgeq %rbx, %r14

	# Step 10: (0,4) -> r8, r12
	movq    %r8, %rbx
	cmpq    %r12, %r8
	cmovgq  %r12, %r8
	cmovgeq %rbx, %r12

	# Step 11: (3,7) -> r11, r15
	movq    %r11, %rbx
	cmpq    %r15, %r11
	cmovgq  %r15, %r11
	cmovgeq %rbx, %r15

	# Step 12: (1,5) -> r9, r13
	movq    %r9, %rbx
	cmpq    %r13, %r9
	cmovgq  %r13, %r9
	cmovgeq %rbx, %r13

	# Step 13: (2,6) -> r10, r14
	movq    %r10, %rbx
	cmpq    %r14, %r10
	cmovgq  %r14, %r10
	cmovgeq %rbx, %r14

	# Step 14: (1,4) -> r9, r12
	movq    %r9, %rbx
	cmpq    %r12, %r9
	cmovgq  %r12, %r9
	cmovgeq %rbx, %r12

	# Step 15: (3,6) -> r11, r14
	movq    %r11, %rbx
	cmpq    %r14, %r11
	cmovgq  %r14, %r11
	cmovgeq %rbx, %r14

	# Step 16: (2,4) -> r10, r12
	movq    %r10, %rbx
	cmpq    %r12, %r10
	cmovgq  %r12, %r10
	cmovgeq %rbx, %r12

	# Step 17: (3,5) -> r11, r13
	movq    %r11, %rbx
	cmpq    %r13, %r11
	cmovgq  %r13, %r11
	cmovgeq %rbx, %r13

	# Step 18: (3,4) -> r11, r12
	movq    %r11, %rbx
	cmpq    %r12, %r11
	cmovgq  %r12, %r11
	cmovgeq %rbx, %r12

	# Store back to [rsi]
	movq    %r8,  0(%rsi)
	movq    %r9,  8(%rsi)
	movq    %r10, 16(%rsi)
	movq    %r11, 24(%rsi)
	movq    %r12, 32(%rsi)
	movq    %r13, 40(%rsi)
	movq    %r14, 48(%rsi)
	movq    %r15, 56(%rsi)

	# Advance to next block
	addq    $64, %rsi
	cmpq    %rax, %rsi
	jb      .Louter_loop

.Lend_outer_loop:
	# Restore callee-saved registers
	popq    %rbp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size sort8, .-sort8
