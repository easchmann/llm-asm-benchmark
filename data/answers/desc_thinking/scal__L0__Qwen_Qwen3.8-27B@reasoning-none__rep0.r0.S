	.text
	.globl scal
	.type scal, @function
scal:
	# Arguments:
	#   %rdi = n
	#   %xmm0 = a (double)
	#   %rsi = x (pointer to array of doubles)
	
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%rcx
	pushq	%rdx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	
	# Save 'a' in a register to keep it available throughout
	movsd	%xmm0, %xmm1	# %xmm1 = a
	
	movq	%rdi, %r12		# %r12 = n
	movq	%rsi, %r13		# %r13 = x
	
	# We'll process 8 doubles at a time using AVX (256-bit = 8 doubles per vector for AVX? 
	# Actually, AVX handles 256 bits = 8 doubles. AVX2 also 256 bits. Let's use 256-bit ops.
	# 256 bits / 64 bits per double = 8 doubles per vector load.
	# But let's be careful: we can use vmovapd for 256-bit loads.
	
	# Calculate how many full blocks of 8 we can process
	# block_count = n >> 3  (since 8 = 2^3)
	movq	%r12, %r14
	shrq	$r14, 3			# %r14 = n / 8 (floor)
	movq	%r12, %r15		# We need r15, let me use another register
	# Actually let me re-plan registers:
	# %r12 = n
	# %r13 = x
	# %r14 = remaining n after processing full blocks
	# %rbx = counter for full blocks
	# %rcx = counter for remainder
	# %rdx = pointer for remainder processing
	# %xmm1 = a (but we need to broadcast it for 256-bit ops)
	
	# Let me redo register allocation more carefully:
	# %r12 = n
	# %r13 = x (base pointer)
	# %xmm1 = a (64-bit)
	# We need a 256-bit version of 'a' for vmulpd
	
	# Broadcast a to 256-bit: vmovddup or vmulps trick, or just use two movsd and build ymm
	# Simpler: create a 256-bit register with all lanes = a
	# We can do: 
	#   movsd %xmm0, %xmm1  (already done, %xmm1 has a in low 64 bits)
	#   Now broadcast: we can use vmovddup ymm, xmm? No, movddup works on xmm.
	#   Let's just do:
	#   vmovsd %xmm0, %xmm1
	#   vmovddup %xmm1, %ymm1  -- this duplicates the low 64 bits to all 4 64-bit lanes of ymm1
	# Wait, movddup duplicates the 64-bit element (for double precision) across the vector.
	# For YMM (256-bit), movddup from XMM would only fill the low 128 bits? No, 
	# Actually, VMOVDUP (YMM, XMM/m128) duplicates the 64-bit element from the source to all 4 double-precision elements in the 256-bit destination. Yes!
	
	# So:
	movsd	%xmm0, %xmm1
	vmovddup %xmm1, %ymm1	# %ymm1 = [a, a, a, a] in 256 bits
	
	# Full blocks of 8
	# Use %rbx as loop counter
	movq	%r12, %rbx
	shrq	$3, %rbx			# %rbx = n / 8
	
	# Pointer for vector processing: start at x
	# Use %rcx as the pointer for vector loop
	movq	%r13, %rcx
	
	# Loop for full 8-element blocks
.Lvec_loop:
	testq	%rbx, %rbx
	jle	.Lvec_done
	
	vmovupd	(%rcx), %ymm0	# Load 8 doubles
	vmulpd	%ymm1, %ymm0, %ymm0	# Multiply each by a
	vmovupd	%ymm0, (%rcx)	# Store back
	
	addq	$64, %rcx		# Advance by 8 * 8 bytes = 64 bytes
	decq	%rbx
	jmp	.Lvec_loop

.Lvec_done:
	# Now handle remainder: n % 8 elements
	# The pointer %rcx is already at x + (n/8)*64
	# Compute remainder count
	movq	%r12, %rdx
	andq	$7, %rdx		# %rdx = n % 8
	
	# Scalar loop for remainder
	movq	%rcx, %r14		# %r14 = pointer to remaining elements
.Lscalar_loop:
	testq	%rdx, %rdx
	jle	.Lscalar_done
	
	movsd	(%r14), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%r14)
	
	addq	$8, %r14
	decq	%rdx
	jmp	.Lscalar_loop

.Lscalar_done:
	# Restore registers
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rdx
	popq	%rcx
	popq	%rbx
	popq	%rbp
	ret

	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
