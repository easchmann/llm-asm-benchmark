	.text
	.globl popcount
	.type popcount, @function

popcount:
	# Parameters:
	# %rdi = n
	# %rsi = a (input array)
	# %rdx = counts (output array)
	
	# If n is 0, we can return early (though problem says n >= 1)
	cmp $0, %rdi
	je .Ldone

	# We'll process elements one at a time.
	# For each element, count the set bits using popcnt instruction.
	# Since we may not have popcnt, we can use a sequence or rely on popcnt.
	# The problem allows SSE2, AVX, AVX2. popcnt is an SSE4a/POPCNT instruction, 
	# not strictly SSE2/AVX/AVX2. Let me think...
	
	# Actually, popcnt is a separate instruction from SSE2/AVX. The problem says 
	# "You may use SSE2, AVX and AVX2 instructions." This might mean we cannot 
	# use popcnt directly. Let me implement popcount manually or use a different approach.
	
	# Actually, let me re-read: "You may use SSE2, AVX and AVX2 instructions. Do not use AVX-512."
	# This doesn't explicitly forbid popcnt, but it's not in those categories. To be safe,
	# I'll implement bit counting manually.
	
	# Alternative: use a loop with a helper that counts bits.
	# We can use the standard bit counting algorithm or use multiply-and-shift tricks.
	
	# For a 64-bit value, we can count bits using:
	# n = n - ((n >> 1) & 0x5555555555555555)
	# n = (n & 0x3333333333333333) + ((n >> 2) & 0x3333333333333333)
	# n = (n + (n >> 4)) & 0x0F0F0F0F0F0F0F0F
	# n = (n * 0x0101010101010101) >> 56
	# But this is for 64-bit. Let me think of a simpler approach.
	
	# Actually, let's just use popcnt if available, but since the problem restricts to SSE2/AVX/AVX2,
	# let me use a different method. I can process 8 bits at a time or use a lookup table.
	
	# Let me use a simple approach: for each 64-bit value, count bits using a series of
	# parallel bit counting operations that work with integer ALU (not SSE/AVX specifically).
	
	# Wait, the ALU instructions (add, and, or, shr, etc.) are basic x86 instructions, not SSE2/AVX.
	# I think using basic ALU for the bit counting is fine; the constraint is about which 
	# SIMD instructions we can use if we choose to vectorize. Since we're doing a simple loop,
	# basic ALU should be acceptable.
	
	# Let me just use a straightforward approach with popcnt-like counting using ALU.
	
	# Actually, I think the safest interpretation is that we can use basic x86 instructions 
	# (ALU) freely, and the constraint is on SIMD (SSE/AVX) instructions. So I'll use ALU 
	# for the bit counting.
	
	mov	%rdi, %rcx		# rcx = counter
	.Lloop:
	mov	(%rsi), %rax		# load 64-bit value
	# Count set bits in %rax, store in %rax
	# Use standard bit counting:
	mov	%rax, %rbx
	# Step 1: n = n - ((n >> 1) & 0x5555555555555555)
	mov	%rbx, %rdx
	shr	$1, %rdx
	and	$0x5555555555555555, %rdx
	sub	%rdx, %rbx
	# Step 2: n = (n & 0x3333333333333333) + ((n >> 2) & 0x3333333333333333)
	mov	%rbx, %rdx
	shr	$2, %rdx
	and	$0x3333333333333333, %rdx
	mov	%rbx, %r8
	and	$0x3333333333333333, %r8
	add	%rdx, %r8
	mov	%r8, %rbx
	# Step 3: n = (n + (n >> 4)) & 0x0F0F0F0F0F0F0F0F
	mov	%rbx, %rdx
	shr	$4, %rdx
	add	%rdx, %rbx
	and	$0x0F0F0F0F0F0F0F0F, %rbx
	# Step 4: n = (n * 0x0101010101010101) >> 56
	mov	%rbx, %rdx
	movabs	$0x0101010101010101, %r8
	mul	%r8
	shr	$56, %rdx
	mov	%rdx, %rax
	# Store count
	mov	%rax, (%rdx)		# counts[i] = count
	add	$8, %rsi		# a++
	add	$8, %rdx		# counts++
	dec	%rcx
	jnz	.Lloop

.Ldone:
	ret

	.size popcount, .-popcount
