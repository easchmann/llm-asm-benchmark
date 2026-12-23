	.section .text
	.globl spark_cfldt
	.type spark_cfldt, @function

spark_cfldt:
	# Parameters:
	#   %rdi = n
	#   %rsi = q (pointer to array of 7*n doubles)
	#   %xmm0 = dx
	#   %xmm1 = cfl
	#
	# Returns: double in %xmm0
	#
	# Compute CFL timestep:
	#   max_rate = max over cells i of (|u_x| + sqrt(gamma*p/rho)) / dx
	#   result = cfl / max_rate, or DBL_MAX if max_rate == 0

	# Save registers we will clobber
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Load dx into xmm3, cfl into xmm4
	movsd	%xmm0, %xmm3
	movsd	%xmm1, %xmm4

	# Load n into r12
	movq	%rdi, %r12

	# Load q pointer into r13
	movq	%rsi, %r13

	# We'll process cells in a loop.
	# Use r14 as index (i * 7 for the base offset in doubles)
	# Each cell has 7 doubles: rho, vx, vy, vz, p, gamma, e

	# Initialize max_rate to 0.0
	movsd	$(0.0), %xmm5  # %xmm5 = max_rate so far

	# If n == 0 (shouldn't happen per spec, but be safe)
	# Actually spec says n >= 1, so we can assume at least one iteration.

	# Main loop: for i = 0 to n-1
	# We'll use a simple scalar loop for clarity and correctness.

.Lloop_start:
	# r14 = i (current cell index)
	# Start with i = 0
	movq	$0, %r14

.Lfor_loop:
	# Compute offset: i * 7 * 8 = i * 56 bytes
	# Or use index in doubles: i * 7, then multiply by 8 for bytes
	# Let's compute byte offset = i * 56
	movq	%r14, %r15
	imulq	$56, %r15    # r15 = i * 56
	leaq	(%r13, %r15), %r11   # r11 = &q[7*i]

	# Load values:
	# q[7*i+0] = rho
	# q[7*i+1] = vx
	# q[7*i+4] = p
	# q[7*i+5] = gamma

	movsd	0(%r11),  %xmm0    # rho
	movsd	8(%r11),  %xmm1    # vx
	movsd	32(%r11), %xmm2    # p
	movsd	40(%r11), %xmm6    # gamma

	# Compute |vx|
	# Use andps with mask to get absolute value
	# Or use a simple approach: if vx < 0, vx = -vx
	# We'll use the SSE way: load sign mask and and
	# Actually, simpler: use sqrtsd after computing sound speed
	# First, compute sound speed = sqrt(gamma * p / rho)

	# Compute gamma * p
	mulsd	%xmm2, %xmm6     # xmm6 = gamma * p

	# Divide by rho
	divsd	%xmm0, %xmm6     # xmm6 = gamma * p / rho

	# Take square root
	sqrtsd	%xmm6, %xmm6    # xmm6 = sqrt(gamma * p / rho) = sound speed

	# Compute |vx|
	# We need to handle the sign of vx
	# Use a conditional move or just check
	# Let's use: abs_vx = vx; if (vx < 0) abs_vx = -vx
	# We can use the SSE2 way with a mask
	# Load a constant mask with all bits set except sign
	# Actually, let's just do it with a test

	# Check if vx < 0
	comisd	%xmm1, %xmm1    # set flags based on vx comparison with 0? No...
	# comisd compares two xmm regs. Let me use a different approach.
	# movsd vx to xmm, then check if negative
	# We'll use: if sign bit is set, negate

	# Get sign of vx
	# One way: and with mask 0x7FFFFFFFFFFFFFFF
	movsd	%xmm1, %xmm7     # copy vx
	# Create mask: we need to AND the bits
	# We can use a constant. But in assembly, let's use a simpler approach.
	# Alternative: use the fact that -(-x) = x, and we can detect negative
	# via the sign bit. Let's use a mask.

	# Actually, a clean way: 
	# movsd vx, %xmm7
	# xorps with 0x8000000000000000 won't work for double in one register easily without shuffle
	# Let me just use a branch-free approach with min/max tricks or just test.

	# Simple approach: test if vx < 0
	comisd	%xmm1, %xmm1
	# This doesn't help. Let me compare with zero.
	# We need a zero double.

	# Let me use a different strategy. I'll define a constant.
	# Actually, let me just use the following:
	# To get |vx|, we can do:
	#   sign_mask = vx & 0x8000000000000000
	#   abs_vx = vx ^ sign_mask
	# But in SSE, we can use andps/orps/xorps after converting to the right format.

	# For a scalar double, we can load the mask into an xmm register.
	# Let me just use a straightforward approach with conditional move.

	# Compare vx with 0
	# We'll load a constant 0.0
	# Actually, we already have various xmm regs. Let me use %xmm5 carefully.
	# No, %xmm5 is our max_rate. Let me use a temp.

	# Let me reconsider register usage:
	# %xmm3 = dx
	# %xmm4 = cfl
	# %xmm5 = max_rate (accumulator)
	# In the loop, we'll use:
	#   %xmm0 = rho
	#   %xmm1 = vx
	#   %xmm2 = p
	#   %xmm6 = gamma (then sound speed)
	#   %xmm7 = temp
	#   %xmm8 = temp

	# For |vx|: 
	# We'll use a comparison and conditional move
	comisd	%xmm1, %xmm1    # This compares vx with vx, which is useless
	# Let me compare vx with 0. I need a 0.0.
	# Let me just move a constant.

	# I'll take a simpler path: use the sign bit via a mask stored in memory.
	# But we can't easily define data in the middle. Let me use an inline constant.

	# Alternative: compute |vx| by: if vx >= 0, |vx| = vx, else -vx
	# We can do:
	#   neg_vx = -vx
	#   if vx < 0, |vx| = neg_vx, else |vx| = vx
	# This can be done with a conditional move if we set flags.

	# Let me set flags by comparing vx to zero
	# I need a zero. Let me use the following trick:
	# movsd $0, %xmm7 -- but we can't inline a double constant easily in AT&T without encoding

	# OK let me just encode a 0.0 as bytes or use a different approach.
	# Actually, I can use: vcmpltsd or similar to set flags, then cmov.

	# Let me define zero as a constant in a data section or just encode it.
	# For simplicity, let me use the following: 
	# The value 0.0 in IEEE 754 is all bits zero. So I can:
	#   xorpd %xmm7, %xmm7   # xmm7 = 0.0
	# Then compare.

	xorpd	%xmm7, %xmm7       # xmm7 = 0.0
	comisd	%xmm7, %xmm1       # compare vx with 0.0, sets flags
	jge	.Lvx_nonneg       # if vx >= 0, go to .Lvx_nonneg

	# vx < 0, so |vx| = -vx
	movsd	%xmm1, %xmm8
	andpd	%xmm7, %xmm8    # Wait, this would zero out vx. That's not right.
	# I want to negate. Let me just negate:
	# Actually, I can just use the fact that -vx = vx - 2*vx or just:
	movsd	%xmm1, %xmm8
	andpd	%xmm1, %xmm8    # This is getting messy

	# Let me restart this part more carefully.
	# To negate a double, we can flip the sign bit.
	# The sign bit is the most significant bit.
	# We can XOR with a mask that has only the sign bit set.
	# For a 64-bit double, the sign bit is bit 63.
	# The mask is 0x8000000000000000.

	# Let me create this mask. I'll store it in a register.
	# I can construct it: 
	#   movq $0x8000000000000000, %xmm7   # but this needs the value
	# In AT&T syntax for inline, we can't easily do this without a constant.

	# Let me take a completely different, cleaner approach for the entire function.

	# Actually, I realize I'm overcomplicating the |vx| part. Let me just use:
	# The absolute value can be computed by ANDing with a mask that clears the sign bit.
	# Mask = 0x7FFFFFFFFFFFFFFF (all bits 1 except the sign bit)
	# abs_vx = vx AND mask

	# I need to get this mask into an XMM register.
	# I can use: 
	#   movd $0x7FFFFFFFFFFFFFFF, %xmm7   # but movd with an immediate 64-bit? No, movd takes a 32-bit operand.
	# 
	# Let me use two 32-bit parts or just load from memory.
	# Actually, I can use: 
	#   movq $0x7FFFFFFFFFFFFFFF, %rax
	#   movq %rax, %xmm7    # but movq from GPR to XMM isn't a standard instruction. It's movq %rax, %xmm7 which does work in modern x86-64.

	movq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm7       # xmm7 = mask to clear sign bit (0x7FFFFFFFFFFFFFFF)

	# Now for |vx|:
	movsd	%xmm1, %xmm8
	andpd	%xmm7, %xmm8     # xmm8 = |vx|

.Lvx_nonneg:
	# At this point, %xmm8 should be |vx|
	# But wait, in the jge case, I skipped the negation. Let me fix the logic.
	# Actually, with the mask approach, I don't need a branch. |vx| = vx AND mask always works.
	# So let me remove the branch and just always do the mask.

	# Let me redo: I already computed xmm8 = |vx| using the mask above.
	# The branch was unnecessary. Let me restructure.

	# Actually, looking back, I did the mask computation before the branch, and in the branch I overwrote xmm8.
	# Let me just always use the mask approach and remove the branch entirely.

	# Since I've already done:
	#   movq $0x7FFFFFFFFFFFFFFF, %rax
	#   movq %rax, %xmm7
	#   movsd %xmm1, %xmm8
	#   andpd %xmm7, %xmm8
	# And then had a jge that skipped... this is buggy.

	# Let me just restructure the whole thing cleanly in my head and rewrite.

	# OK, I'm going to scrap the current messy approach and write it cleanly.
	# The key insight: |vx| = vx & 0x7FFFFFFFFFFFFFFF (clear sign bit). No branch needed.

	# Let me restart the computation for this cell:
	# We have:
	#   xmm0 = rho
	#   xmm1 = vx  
	#   xmm2 = p
	#   xmm6 = sound_speed (already computed as sqrt(gamma*p/rho))
	#
	# We need rate = (|vx| + sound_speed) / dx
	#   |vx| = vx & mask

	movq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm7        # mask to clear sign bit

	# |vx|
	movsd	%xmm1, %xmm8
	andpd	%xmm7, %xmm8      # xmm8 = |vx|

	# rate = (|vx| + sound_speed) / dx
	addsd	%xmm6, %xmm8     # xmm8 = |vx| + sound_speed
	divsd	%xmm3, %xmm8     # xmm8 = (|vx| + sound_speed) / dx

	# Update max_rate: max_rate = max(max_rate, rate)
	comisd	%xmm5, %xmm8     # compare max_rate with rate
	jge	.Lno_update      # if max_rate >= rate, no update

	# max_rate < rate, update
	movsd	%xmm8, %xmm5     # xmm5 = max_rate = rate

.Lno_update:
	# Increment i
	addq	$1, %r14
	cmpq	%r12, %r14
	jl	.Lfor_loop

	# After loop, compute result = cfl / max_rate
	# If max_rate == 0, return DBL_MAX
	# DBL_MAX = 1.7976931348623157e+308
	# In hex: 0x7FEFFFFFFFFFFFFF

	xorpd	%xmm7, %xmm7       # xmm7 = 0.0
	comisd	%xmm7, %xmm5       # compare max_rate with 0
	je	.Lreturn_dbmax     # if max_rate == 0, return DBL_MAX

	# result = cfl / max_rate
	divsd	%xmm5, %xmm4       # xmm4 = cfl / max_rate
	movsd	%xmm4, %xmm0       # return in xmm0

.Ldone:
	jmp	.Lend

.Lreturn_dbmax:
	# Return DBL_MAX = 0x7FEFFFFFFFFFFFFF
	movq	$0x7FEFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm0         # xmm0 = DBL_MAX

.Lend:
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popl	%rbp
	ret
	.size spark_cfldt, .-spark_cfldt

	.section .note.GNU-stack, "", @progbits
