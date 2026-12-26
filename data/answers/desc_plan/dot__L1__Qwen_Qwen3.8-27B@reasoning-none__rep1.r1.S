	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function

dot:
	# rdi = n
	# rsi = x
	# rdx = y

	# Set up working registers
	movq	%rsi, %rax		# rax = x pointer
	movq	%rdx, %rcx		# rcx = y pointer
	movq	%rdi, %r8		# r8 = n (remaining count)

	# Zero out the accumulator (all 4 lanes)
	pxor	%xmm0, %xmm0		# s = 0 (as packed double vector)

	# Main vectorized loop: process 4 doubles at a time
.Lmain_loop:
	cmpq	$4, %r8
	jl	.Ltail_loop		# if n < 4, go to tail

	# Load 4 doubles from x and y
	movups	(%rax), %xmm1
	movups	(%rcx), %xmm2

	# Multiply and accumulate
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0

	# Advance pointers and decrement counter
	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %r8

	jmp	.Lmain_loop

.Ltail_loop:
	testq	%r8, %r8
	jz	.Lreduce		# if n == 0, go to reduce

	# Scalar tail: process one double at a time
	movsd	(%rax), %xmm1
	movsd	(%rcx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	addq	$8, %rax
	addq	$8, %rcx
	decq	%r8
	jmp	.Ltail_loop

.Lreduce:
	# Reduce the 4 partial sums in xmm0 to a single scalar
	# The 4 doubles are at offsets 0, 8, 16, 24
	# Extract lane 1 (8 bytes) and add to lane 0
	movhpd	%xmm0, %xmm1		# xmm1 = {s[1], s[2]} (upper half)
	addpd	%xmm0, %xmm1		# xmm1 = {s[0]+s[1], s[2]+s[3]}
	# Now extract lane 1 of xmm1 and add to lane 0
	movhpd	%xmm1, %xmm2		# xmm2 = {s[0]+s[1], s[2]+s[3]} upper = {s[2]+s[3]}
	# Wait, movhpd copies the high double to the low double of the destination
	# So movhpd %xmm1, %xmm2 gives xmm2 = {high64(xmm1), high64(xmm1)} = {s[2]+s[3], s[2]+s[3]}
	# But we want to add high64(xmm1) to low64(xmm1)
	# Let's do it differently

	# xmm0 contains {s0, s1, s2, s3}
	# Add s2+s3 to s0+s1:
	# First, get s2+s3 by shifting: movhlps or extract
	# Actually, let's use a cleaner approach:

	# We have xmm0 = {s0, s1, s2, s3}
	# Compute s0+s1 and s2+s3:
	# Extract upper half: {s2, s3}
	movhpd	%xmm0, %xmm1		# xmm1 = {s2, s3} (but actually movhpd copies high 64 bits to low 64 bits, so xmm1 = {s2, s2}? No.
	# movhpd: "Move Packed Doubleword High to Low"
	# For 128-bit operands: dest = {src[63:0], src[63:0]} if source is 128-bit? No.
	# Actually, movhpd src, dest (when dest is XMM and src is XMM) copies the high doubleword of src to the low doubleword of dest.
	# So movhpd %xmm0, %xmm1 makes xmm1 = {s2, ?} where s2 is the high double of xmm0, and the high double of xmm1 is unchanged (or undefined in some cases, but since we just pxor'd earlier... actually xmm1 was used, let's be safe).

	# Let me redo this more carefully with clear steps.

	# Start: xmm0 = {s0, s1, s2, s3} where s0 is at offset 0, s1 at 8, s2 at 16, s3 at 24
	# Step 1: Add s2+s3 to s0+s1
	# We can do:
	#   Extract high 64 bits of xmm0 (which is s2 at low, s3 at high of that 64-bit lane)
	#   Actually, the 128-bit xmm0 has:
	#   bytes 0-7: s0
	#   bytes 8-15: s1
	#   bytes 16-23: s2
	#   bytes 24-31: s3
	# So high 64 bits (bytes 16-31) = {s2, s3}
	# We want to compute {s0+s2, s1+s3}
	# Then compute (s0+s2)+(s1+s3)

	# Use movhpd to get {s2, s3} into xmm1 (low 64 bits)
	movhpd	%xmm0, %xmm1		# xmm1 low 64 = bytes 16-31 of xmm0 = {s2, s3}
	# But wait, movhpd for 128-bit source to 128-bit dest:
	# The instruction is: movhpd src, dst
	# It copies the high 64 bits of src to the low 64 bits of dst.
	# So xmm1[63:0] = xmm0[127:64] = {s2, s3}
	# xmm1[127:64] is undefined (but we don't care)

	# Now add xmm0 and xmm1 (element-wise, but only low 64 bits matter)
	addpd	%xmm1, %xmm0		# xmm0 = {s0+s2, s1+s3, *, *}

	# Now extract high 64 bits of xmm0 (which is s1+s3) and add to low 64 bits (s0+s2)
	movhpd	%xmm0, %xmm1		# xmm1[63:0] = xmm0[127:64] = s1+s3
	# Wait, after addpd, xmm0[127:64] = s1+s3 (since we added {s2,s3} to {s0,s1}... no)
	# Let's re-examine: 
	# Original xmm0 = {s0, s1, s2, s3}
	# xmm1 after movhpd = {s2, s3} in low 64 bits
	# addpd xmm1, xmm0: 
	#   xmm0[0] += xmm1[0] => s0 + s2
	#   xmm0[1] += xmm1[1] => s1 + s3
	#   xmm0[2] += xmm1[2] => s2 + s2 (but xmm1[2] is undefined/whatever)
	#   xmm0[3] += xmm1[3] => s3 + s3
	# So now xmm0[63:0] = {s0+s2, s1+s3}
	# And xmm0[127:64] = {s2+undefined, s3+undefined} - garbage

	# Now we want (s0+s2) + (s1+s3)
	# Extract high 64 bits of xmm0... but they're garbage.
	# Instead, we know xmm0[127:64] should be {s1+s3, *} but it's not.

	# Better approach: after addpd, we have the sum of pairs in the low 64 bits.
	# We need to add the two doubles in the low 64 bits together.
	# xmm0[63:0] contains {s0+s2, s1+s3}
	# We want (s0+s2) + (s1+s3)

	# Move high double of the low 64 bits to a temp
	# The low 64 bits of xmm0 are at bytes 0-7 (s0+s2) and bytes 8-15 (s1+s3)
	# So we need to add xmm0[15:8] to xmm0[7:0]

	# Use movhpd again? No, we need to extract just the high 64 bits of the low 128 bits... 
	# Actually, let's just reload/extract properly.

	# Simpler: after we have xmm0 = {a, b, c, d} where a=s0+s2, b=s1+s3, we can:
	# - Store or extract b and add to a

	# Let's use a different reduction:
	# From original xmm0 = {s0, s1, s2, s3}:
	# 1. Add s2 to s0: extract s2, add to s0
	# 2. Add s3 to s1: extract s3, add to s1
	# 3. Add result0 to result1

	# Even simpler for the final reduction:
	# After the main loop and tail, xmm0 has 4 partial sums.
	# Let's just do:

	# Reload the approach - clear xmm0 and redo reduction cleanly
	# Actually, let me just redo the reduction from scratch with correct logic.

	# xmm0 = {s0, s1, s2, s3}
	# Compute t1 = s0 + s1, t2 = s2 + s3, then return t1 + t2

	# Step 1: t1 = s0 + s1
	# We can extract s1 and add to s0 (scalar), or use SIMD.

	# Let's do scalar extraction since it's only 4 elements:
	# Extract s0 (low double), s1, s2, s3 using movsd with indices... but we only have xmm0.

	# Cleaner SIMD reduction:
	# Add upper half to lower half:
	#   xmm1 = {s2, s3} (extracted)
	#   xmm0 += xmm1 => {s0+s2, s1+s3, *, *}
	# Then add upper 64 to lower 64 of the result:
	#   But we need {s1+s3} which is in the high 64 of the low 128...

	# I'll use a well-known pattern:
	# 1. movhpd xmm0, xmm1   # xmm1 = {s2, s3} (low 64 of xmm1)
	# 2. addpd xmm1, xmm0    # xmm0 = {s0+s2, s1+s3, garbage, garbage}
	# 3. Now we need to add the two doubles in xmm0's low 64 bits
	# 4. movhpd xmm0, xmm1   # This gives xmm1 low 64 = xmm0 high 64 = garbage. Not good.

	# The issue is that after step 2, the useful values are only in the low 64 bits.
	# We need to split those two doubles and add them.

	# Solution: 
	# After addpd, xmm0[7:0] = s0+s2, xmm0[15:8] = s1+s3
	# We can use:
	#   movq to move the low 64 bits to a general purpose register? No, we want to stay in XMM.
	#   Or: shuffle/permute.

	# Actually, the simplest fix: after computing {s0+s2, s1+s3} in the low 64 bits,
	# we can use:
	#   pshufd to duplicate, or just extract and add.

	# Let's just do it with scalar extractions at the end. It's only 4 elements.

	# Save xmm0 to memory? No, let's just use movsd to extract each and add.

	# Extract s0, s1, s2, s3 from the original before reduction... but we already modified xmm0.

	# OK let me restructure: keep a copy or do the reduction in a way that's correct.

	# Correct reduction:
	# From xmm0 = {s0, s1, s2, s3}:
	# 1. Compute t = s0 + s1 + s2 + s3
	# 2. Use:
	#    a) Extract s2+s3: movhpd xmm0, xmm1 -> xmm1 low 64 = {s2, s3}
	#    b) addpd xmm1, xmm0 -> xmm0 = {s0+s2, s1+s3, x, y}
	#    c) Now extract the second double of the first 64 bits: 
	#       We can use movmskpd or... simpler: just use one more addpd with a permute.

	# Actually, let's just use a store to stack or use scalar adds.
	# Since this is only done once, scalar extraction is fine.

	# Store xmm0 to a temporary location? We don't have a stack frame. 
	# We can use the stack for this.

	# But wait, we can do it purely in XMM:
	# After step (b), xmm0[63:0] = {s0+s2, s1+s3}
	# We need to add these two 64-bit values.
	# Use: 
	#   movhpd to get s1+s3... but it's in the high 64 of the low 128, which is bits 63-15? No.
	#   In xmm0 (128-bit), bits 0-63 = {s0+s2, s1+s3}, bits 64-127 = garbage
	#   So we need to add xmm0[63:32]... no, doubles are 64 bits.
	#   s0+s2 is at bits 0-63, s1+s3 is at bits 64-127? NO.
	#   In a 128-bit XMM register, two packed doubles occupy the full 128 bits:
	#   bits 0-63: first double
	#   bits 64-127: second double
	#   So after addpd, xmm0[0:63] = s0+s2, xmm0[64:127] = s1+s3
	#   Now we want to add these two.
	#   We can extract the high 64 bits (s1+s3) and add to the low 64 bits (s0+s2).
	#   movhpd xmm0, xmm1: this copies bits 64-127 of xmm0 to bits 0-63 of xmm1.
	#   So xmm1[0:63] = s1+s3
	#   Then addsd xmm1, xmm0: adds the scalar double in xmm1 to the low double of xmm0.
	#   But wait, addsd only adds the scalar (low 64 bits). So:
	#   addsd xmm1, xmm0: xmm0[0:63] += xmm1[0:63] => (s0+s2) + (s1+s3)
	#   And xmm0[64:127] is unchanged (garbage, but we don't care).

	# Let's redo the .Lreduce section properly.

.Lreduce:
	# xmm0 = {s0, s1, s2, s3}
	# Step 1: Add upper half to lower half
	movhpd	%xmm0, %xmm1		# xmm1[63:0] = xmm0[127:64] = {s2, s3}
	addpd	%xmm1, %xmm0		# xmm0 = {s0+s2, s1+s3, *, *}

	# Step 2: Add the two resulting doubles
	movhpd	%xmm0, %xmm1		# xmm1[63:0] = xmm0[127:64] = s1+s3
	addsd	%xmm1, %xmm0		# xmm0[63:0] = (s0+s2) + (s1+s3)

	# Now xmm0 contains the final result in its low 64 bits
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
