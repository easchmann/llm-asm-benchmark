	.text
	.globl dot
	.type dot, @function

dot:
	# Arguments:
	# rdi = n
	# rsi = x
	# rdx = y
	# Return: xmm0

	# Save callee-saved registers we might need
	# We'll use rbx for the loop counter (remaining n)
	# Actually, let's just use registers directly without a full frame if possible
	# But we need to be careful with stack alignment if we spill.
	# Let's just save rax, rbx, r12, r13, r14, r15 if needed, or just use fewer.
	
	# Let's use:
	# rax = n (counter)
	# rsi = x pointer
	# rdx = y pointer
	# r8, r9, r10, r11 for temporaries if needed
	# YMM0-YMM3 for vector ops
	# XMM0 for final result / scalar tail
	
	# System V ABI: we must preserve rbx, rbp, r12-r15
	# We won't use rbp, but let's save rbx and r12-r15 just in case? 
	# Actually, for a leaf function, we can avoid saving if we don't use them.
	# Let's see what we need.
	# We need: n, x, y.
	# Vector loop: 
	#   load 4 doubles from x, 4 from y
	#   mul, add to accumulator
	#   increment pointers, decrement n by 4
	# Tail loop:
	#   scalar mul/add for remaining 0-3 elements
	
	# Let's use:
	# rax = remaining count
	# rsi = x
	# rdx = y
	# r8 = temp
	# r9 = temp
	# r10 = temp
	# r11 = temp
	# YMM0 = accumulator for vector part
	# XMM1 = scalar tail accumulator
	# XMM2, XMM3 = temp for vector loads/muls
	
	# We don't need rbx, rbp, r12-r15, so no need to save them.
	# But we do need to ensure stack alignment if we spill to stack.
	# We won't spill, so we're fine.
	
	# Initialize vector accumulator to zero
	vxorps ymm0, ymm0, ymm0
	
	# Move n to rax
	mov rax, rdi
	
	# Check if we have at least 4 elements for vector loop
	# If not, jump to tail
	cmp rax, 4
	jb .Ltail

.Lvector_loop:
	# Load 4 doubles from x
	vmovups ymm1, [rsi]
	# Load 4 doubles from y
	vmovups ymm2, [rdx]
	# Multiply
	vmulpd ymm1, ymm1, ymm2
	# Add to accumulator
	vaddpd ymm0, ymm0, ymm1
	# Increment pointers
	add rsi, 32
	add rdx, 32
	# Decrement count
	sub rax, 4
	# Check if we have more
	cmp rax, 4
	jge .Lvector_loop

.Ltail:
	# Initialize scalar tail accumulator
	vxorps xmm1, xmm1, xmm1
	
	# Process remaining 0-3 elements
	# rax holds remaining count (0, 1, 2, or 3)
	# We can just do a loop here, or unroll. Let's do a simple loop.
	
.Ltail_loop:
	cmp rax, 0
	je .Lcombine
	# Load scalar from x
	vmulpd xmm2, xmmword ptr [rsi], xmmword ptr [rdx]
	# Wait, vmulpd operates on packed doubles. We want scalar multiply.
	# Use mulsd:
	movsd xmm2, [rsi]
	movsd xmm3, [rdx]
	mulsd xmm2, xmm2, xmm3
	addsd xmm1, xmm1, xmm2
	# Increment pointers
	add rsi, 8
	add rdx, 8
	# Decrement count
	dec rax
	jmp .Ltail_loop

.Lcombine:
	# Now we have:
	# ymm0: 4 partial sums from vector loop
	# xmm1: scalar sum from tail loop
	# We need to sum the 4 elements in ymm0 and add xmm1.
	
	# Extract low 128 bits of ymm0
	vextractf128 xmm2, ymm0, 0
	# Extract high 128 bits of ymm0
	vextractf128 xmm3, ymm0, 1
	# Add them together
	vaddpd xmm2, xmm2, xmm3
	# Now xmm2 has [y0+y2, y1+y3]
	# Extract high 64 bits of xmm2
	# Use vmovhpd or just add the two doubles in xmm2
	# Let's add the two doubles in xmm2:
	# xmm2[0] + xmm2[1]
	# We can do:
	movapd xmm3, xmm2
	# We need to swap or just add. Let's use a temporary.
	# Actually, we can just do:
	# xmm3 = xmm2 (copy)
	# Then extract high double of xmm3, add to low double of xmm2
	
	# Simpler: store to stack, load, add. But let's avoid stack.
	# Use vmovhpd to get high double, vmovlpd to get low double?
	# vmovhpd and vmovlpd are SSE2, but they work on XMM.
	
	# Let's just do:
	# xmm3 = high 64 of xmm2
	vpermilpd xmm3, xmm2, 0x01  # Swap the two doubles in xmm2, so xmm3[0] = old xmm2[1]
	# Wait, vpermilpd xmm3, xmm2, 0x01 swaps the two 64-bit elements.
	# So xmm3[0] = xmm2[1], xmm3[1] = xmm2[0]
	# Now add xmm2[0] + xmm3[0]
	addsd xmm2, xmm2, xmm3
	# Now xmm2[0] has the sum of all 4 vector partial sums.
	
	# Add the tail sum (xmm1)
	addsd xmm2, xmm2, xmm1
	
	# Move result to xmm0
	movapd xmm0, xmm2
	
	# Restore callee-saved registers (we didn't use any, so nothing to do)
	# But wait, did we use any? No.
	# Return
	ret
	.size dot, .-dot
