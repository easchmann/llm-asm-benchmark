	.text
	.globl bicg
	.type bicg, @function
bicg:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# r is at 8(%rsp)
	# Save m in a callee-saved register? No, we'll just use it carefully.
	# Actually, let's use the plan but fix any issues.
	# The plan uses rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r10=r.
	# But rdi, rsi, rdx, rcx, r8, r9 are caller-saved. We can use them freely.
	# Let's follow the plan.
	
	# Load r into r10
	movq 8(%rsp), %r10
	
	# Save the original values? No, we can use them as needed.
	# But we need m throughout. Let's keep m in a register.
	# Actually, rdi = m. Let's keep it.
	# But we also need n (rsi), A (rdx), s (rcx), q (r8), p (r9).
	# These are all caller-saved, so we can use them.
	
	# Step 1: Clear s to 0.
	# s has m elements.
	# Vector part: while (j < m & -4), j += 4
	# Scalar part: while (j < m), j += 1
	
	# Let's compute m & -4 first.
	movq %rdi, %r11
	andq $-4, %r11
	# r11 = m & -4
	
	# Clear s vector part
	movq %rcx, %rax  # rax = pointer to current element
	movq %r11, %rbx  # rbx = vector limit (multiple of 4)
	
	# We need to clear s[0..m-1] = 0.
	# Vector: for j = 0; j < r11; j += 4
	# Let's use a loop.
	
	# Actually, let me reconsider the approach. The plan is good but let me write it out.
	
	# Clear s
	# j = 0
	movq $0, %rax
	# vector part
	jmp .clear_s_check
.clear_s_loop:
	vpxor %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%rcx,%rax,8)
	addq $4, %rax
.clear_s_check:
	cmpq %r11, %rax
	jl .clear_s_loop
	
	# scalar part
	cmpq %rdi, %rax
	je .clear_s_done
.clear_s_scalar:
	vxorpd %xmm0, %xmm0, %xmm0
	vmovsd %xmm0, (%rcx,%rax,8)
	addq $1, %rax
	cmpq %rdi, %rax
	jl .clear_s_scalar
.clear_s_done:
	
	# Now the main loop over n rows.
	# rsi = n (number of rows remaining)
	# rdx = A (pointer to current row)
	# r8 = q (pointer to current element of q)
	# r10 = r (pointer to current element of r)
	# rcx = s (pointer to s, fixed)
	# r9 = p (pointer to p, fixed)
	
	# r11 = m & -4 (already computed)
	# rdi = m (total columns)
	
	# Check if n > 0
	cmpq $0, %rsi
	jle .end
	
.main_loop:
	# For row i:
	# q[i] = 0.0 (we'll accumulate into it)
	# For j = 0 to m-1:
	#   s[j] += r[i] * A[i][j]
	#   q[i] += A[i][j] * p[j]
	
	# Load r[i] into a register/broadcast
	# r[i] is at r10
	movsd (%r10), %xmm0
	vbroadcastsd %xmm0, %ymm3  # ymm3 = broadcast of r[i]
	
	# Clear ymm2 for dot product accumulation
	vpxor %ymm2, %ymm2, %ymm2
	
	# Vector part of inner loop: j from 0 to r11, step 4
	movq $0, %rax  # j = 0
	
	# Check if we have vector part
	cmpq $0, %r11
	jle .scalar_part_start  # if m < 4, skip vector part
	
.vector_loop:
	# Load A[i][j..j+3]
	vmovupd (%rdx,%rax,8), %ymm4
	# Load p[j..j+3]
	vmovupd (%r9,%rax,8), %ymm5
	# ymm2 += A * p
	vmulpd %ymm5, %ymm4, %ymm1
	vaddpd %ymm1, %ymm2, %ymm2
	# s[j..j+3] += A * r[i]
	# ymm4 * ymm3 (r[i] broadcast)
	vmulpd %ymm3, %ymm4, %ymm1
	# load s[j..j+3]
	vmovupd (%rcx,%rax,8), %ymm5
	vaddpd %ymm1, %ymm5, %ymm5
	vmovupd %ymm5, (%rcx,%rax,8)
	
	addq $4, %rax
	cmpq %r11, %rax
	jl .vector_loop
	
.scalar_part_start:
	# Scalar part: from rax to m-1
	cmpq %rdi, %rax
	je .reduce_and_store_q
	
.scalar_loop:
	# A[i][j]
	movsd (%rdx,%rax,8), %xmm0
	# p[j]
	movsd (%r9,%rax,8), %xmm1
	# Multiply and add to q accumulator (xmm2)
	vmulsd %xmm1, %xmm0, %xmm0
	vaddsd %xmm0, %xmm2, %xmm2
	# r[i] * A[i][j]
	movsd (%r10), %xmm1  # r[i]
	vmulsd %xmm1, %xmm0, %xmm0  # Wait, xmm0 was overwritten. Let me reload.
	
	# Let me redo this more carefully.
	# Load A[i][j]
	movsd (%rdx,%rax,8), %xmm4
	# Load p[j], multiply with A, add to accumulator
	movsd (%r9,%rax,8), %xmm1
	vmulsd %xmm4, %xmm1, %xmm0  # xmm0 = A * p[j]
	vaddsd %xmm0, %xmm2, %xmm2  # accumulate for q
	# Load r[i], multiply with A, add to s[j]
	movsd (%r10), %xmm1
	vmulsd %xmm4, %xmm1, %xmm0  # xmm0 = A * r[i]
	movsd (%rcx,%rax,8), %xmm1
	vaddsd %xmm0, %xmm1, %xmm0
	vmovsd %xmm0, (%rcx,%rax,8)
	
	addq $1, %rax
	cmpq %rdi, %rax
	jl .scalar_loop
	
.reduce_and_store_q:
	# If we had vector part, reduce ymm2 to scalar and add to xmm2
	# But we need to know if we actually did vector iterations.
	# Let me check: if rax > 0 (i.e., we did vector iterations), reduce.
	# Actually, let's just always check. If m >= 4, we did vector part.
	# The vector part accumulates into ymm2. We need to reduce it.
	
	# Reduce ymm2 to a scalar
	# ymm2 contains 4 doubles. Add them.
	vextractf128 $1, %ymm2, %ymm1  # high 128 bits
	vaddpd %ymm1, %ymm2, %ymm2     # add high to low
	# Now xmm2 has two doubles.
	vextractf128 $1, %ymm2, %ymm1  # Wait, this doesn't work for extracting from ymm after vaddpd.
	
	# Let me use a different reduction:
	# ymm2 = [a0, a1, a2, a3]
	# Extract high: xmm1 = [a2, a3]
	# xmm2 = [a0, a1]
	# xmm2 += xmm1 -> [a0+a2, a1+a3]
	# Then add the two lanes:
	# Move upper to temp, add.
	
	# Actually, let me redo the reduction properly.
	# After the vector loop, ymm2 has the 4-element sum.
	# Reduce to scalar:
	
	# Let me save the state before reduction.
	# If we entered the scalar part with rax == 0, no vector iterations were done, so ymm2 is 0.
	# But we cleared ymm2 at the start, so it's fine to always reduce.
	
	# Reduce ymm2:
	vextractf128 $1, %ymm2, %ymm1
	vaddpd %ymm1, %ymm2, %ymm2
	# Now xmm2 (low 128 of ymm2) has [a0+a2, a1+a3]
	# Extract upper 64 bits of xmm2
	vextractf128 $1, %ymm2, %ymm1
	# Hmm, this is getting confused. Let me use explicit 64-bit extracts.
	
	# Let me use a cleaner approach:
	# ymm2 = [a0, a1, a2, a3]
	vpermilpd $0x4e, %ymm2, %ymm1  # ymm1 = [a2, a0, a3, a1]? Let me check.
	# Actually, let me just use horizontal adds or manual.
	
	# Simplest: extract each element or use shuffle.
	# Let me use:
	vextractf128 $1, %ymm2, %ymm1   # xmm1 = [a2, a3], xmm2 = [a0, a1]
	vaddpd %ymm1, %ymm2, %ymm2      # xmm2 = [a0+a2, a1+a3]
	# Now add the two lanes of xmm2:
	vmovsd 8(%rip), ...  # No, let me just use a shuffle.
	
	# To add the two doubles in xmm2:
	# Shuffle to get [a1+a3, a0+a2] then add, or:
	vshufpd $0x01, %ymm2, %ymm2, %ymm1  # ymm1 = [a1+a3, a0+a2, a1+a3, a0+a2]
	vextractf128 $0, %ymm1, %xmm1
	vaddsd (%rsp+8), ...  # No.
	
	# Let me just do:
	# xmm2 = [x, y] where x = a0+a2, y = a1+a3
	# Move y to xmm1, add x+y
	vmovsd 8(%rsp), ...  # This is messy.
	
	# Let me use a different approach. I'll just reduce manually:
	# After vector loop, ymm2 has [a0, a1, a2, a3]
	# I'll extract all four and add them in scalar.
	
	# Actually, the cleanest way:
	vextractf128 $1, %ymm2, %ymm1
	vaddpd %ymm1, %ymm2, %ymm2
	# xmm2 = [a0+a2, a1+a3]
	# Now I need to add these two.
	# Use vpermilpd to swap lanes:
	vpermilpd $0x01, %ymm2, %ymm1  # ymm1 lane0 = [a1+a3, a0+a2]
	vextractf128 $0, %ymm1, %xmm1
	vaddsd %xmm1, %xmm2, %xmm2  # Wait, this adds the whole xmm? No.
	# Actually vaddsd adds one scalar. Let me use:
	# xmm2 = [x, y], xmm1 = [y, x] (after perm)
	# vaddsd %xmm1, %xmm2, %xmm2 would add the first element: x + y.
	
	# Let me verify: vpermilpd $0x01 swaps lane 0 and lane 1 within each 128-bit half.
	# So if ymm2 = [x, y, x, y] (after the earlier add), then vpermilpd $0x01 gives [y, x, y, x].
	# vextractf128 $0 gives xmm1 = [y, x].
	# vaddsd %xmm1, %xmm2, %xmm2: adds element 0 of xmm1 (y) to element 0 of xmm2 (x) -> x+y.
	# Good.
	
	# But wait, I need to be careful. Let me redo:
	
	# I'll restructure. After the vector loop, I reduce ymm2 and add to the scalar accumulator xmm2.
	# But I also need to make sure the scalar accumulator is properly initialized.
	
	# Let me restart the main loop body more carefully.

.end:
	vzeroupper
	ret

# Let me rewrite this more carefully from scratch.
