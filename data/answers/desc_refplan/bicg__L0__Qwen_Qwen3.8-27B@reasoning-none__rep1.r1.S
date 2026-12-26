	.text
	.globl bicg
	.type bicg, @function

bicg:
	# System V calling convention:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# 7th argument r is at 8(%rsp)
	
	movq 8(%rsp), %r10        # r10 = r pointer
	
	# Save m and n in callee-saved registers or keep in caller-saved
	# rdi = m, rsi = n
	# We need m throughout, so let's keep rdi = m
	# rsi = n (number of rows)
	# rdx = A pointer
	# rcx = s pointer
	# r8 = q pointer
	# r9 = p pointer
	# r10 = r pointer
	
	# Compute m & -4 for vector alignment
	movq %rdi, %r11
	andq $-4, %r11            # r11 = m & ~3 (largest multiple of 4 <= m)
	
	# Step 1: Clear s to 0.0
	# s has m doubles
	movq $0, %rax             # j = 0
	
	# Vector part: clear 4 doubles at a time
	# while (j < r11)
	cmpq %r11, %rax
	je .clear_s_scalar
.clear_s_vec:
	vxorpd %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%rcx,%rax,8)
	addq $4, %rax
	cmpq %r11, %rax
	jl .clear_s_vec
.clear_s_scalar:
	# Scalar part: clear remaining
	cmpq %rdi, %rax
	je .main_loop_check
.clear_s_loop:
	vxorpd %xmm0, %xmm0, %xmm0
	vmovsd %xmm0, (%rcx,%rax,8)
	addq $1, %rax
	cmpq %rdi, %rax
	jl .clear_s_loop
	
.main_loop_check:
	# Check if n > 0
	cmpq $0, %rsi
	jle .done
	
	# Main loop: for each row i
	# rsi = n (rows remaining)
	# rdx = A (current row pointer)
	# r8 = q (current q element pointer)
	# r10 = r (current r element pointer)
	# rcx = s (fixed)
	# r9 = p (fixed)
	
.main_loop:
	# For row i:
	# Load r[i] and broadcast to ymm3
	movsd (%r10), %xmm0
	vbroadcastsd %xmm0, %ymm3   # ymm3 = r[i] broadcast
	
	# Initialize ymm2 to 0 for dot product accumulator
	vxorpd %ymm2, %ymm2, %ymm2
	
	# Vector part of inner loop: j from 0 to r11, step 4
	movq $0, %rax  # j = 0
	cmpq %r11, %rax
	je .scalar_part_start
	
.vector_loop:
	# Load A[i][j..j+3]
	vmovupd (%rdx,%rax,8), %ymm4
	# Load p[j..j+3]
	vmovupd (%r9,%rax,8), %ymm5
	
	# ymm2 += A * p
	vmulpd %ymm5, %ymm4, %ymm1    # ymm1 = A * p
	vaddpd %ymm1, %ymm2, %ymm2   # ymm2 += A * p
	
	# s[j..j+3] += A * r[i]
	vmulpd %ymm3, %ymm4, %ymm1    # ymm1 = A * r[i]
	vmovupd (%rcx,%rax,8), %ymm5 # load s[j..j+3]
	vaddpd %ymm1, %ymm5, %ymm5   # s += A*r[i]
	vmovupd %ymm5, (%rcx,%rax,8)  # store s[j..j+3]
	
	addq $4, %rax
	cmpq %r11, %rax
	jl .vector_loop
	
.scalar_part_start:
	# Scalar part: from rax to m-1
	cmpq %rdi, %rax
	je .reduce_q
	
	# Initialize scalar accumulator for q in xmm2 (low 64 bits)
	vxorpd %xmm2, %xmm2, %xmm2
	
.scalar_loop:
	# Load A[i][j]
	movsd (%rdx,%rax,8), %xmm4
	# Load p[j]
	movsd (%r9,%rax,8), %xmm1
	
	# q += A * p[j]
	vmulsd %xmm4, %xmm1, %xmm0   # xmm0 = A * p[j]
	vaddsd %xmm0, %xmm2, %xmm2  # accumulate q
	
	# s[j] += A * r[i]
	movsd (%r10), %xmm1          # r[i]
	vmulsd %xmm4, %xmm1, %xmm0  # xmm0 = A * r[i]
	movsd (%rcx,%rax,8), %xmm1  # load s[j]
	vaddsd %xmm0, %xmm1, %xmm0  # s[j] += A*r[i]
	vmovsd %xmm0, (%rcx,%rax,8)  # store s[j]
	
	addq $1, %rax
	cmpq %rdi, %rax
	jl .scalar_loop
	
.reduce_q:
	# Reduce ymm2 to scalar and add to xmm2
	# ymm2 = [a0, a1, a2, a3]
	# Extract high 128 bits: xmm1 = [a2, a3]
	vextractf128 $1, %ymm2, %xmm1
	# Add: xmm2_low = [a0, a1] + [a2, a3] = [a0+a2, a1+a3]
	# But we need to be careful. ymm2's low 128 is in xmm2.
	vaddpd %xmm1, %xmm2, %xmm2   # xmm2 = [a0+a2, a1+a3]
	
	# Now add the two doubles in xmm2
	# Shuffle to swap lanes: vshufpd $0x01, %xmm2, %xmm2, %xmm1
	# This gives xmm1 = [a1+a3, a0+a2] (swapped)
	# Then add the first element of each
	vshufpd $0x01, %xmm2, %xmm2, %xmm1
	vaddsd %xmm1, %xmm2, %xmm2   # xmm2 = [a0+a1+a2+a3, ...]
	
	# Store q[i] = xmm2
	vmovsd %xmm2, (%r8)
	
	# Advance pointers
	addq %rdi, %rdx              # A += m * 8 bytes (since rdi=m, and we want m*8)
	# Wait, we need to add m*8. Let's do it properly.
	# Actually, rdx should advance by m*8. Let's use a different approach.
	# We saved m in rdi. So add m*8 to rdx.
	# But we already used rdi. Let's compute the offset.
	# Actually, we can do: lea (rdx, rdi*8), %rdx but that's not right for advancing.
	# Let's just add m*8:
	# We need to multiply m by 8 and add to rdx.
	# Use: addq (%rdi, ...), no. Let's use a temporary.
	# Actually, we can do: movq %rdi, %rax; shlq $3, %rax; addq %rax, %rdx
	# But that's inefficient. Let's use: lea with a multiplier.
	# Actually, the simplest: since m is in rdi, we can do:
	#   addq %rdi, %rdx  -- no, that adds m, not m*8.
	# Let's use: lea (, %rdi, 8), %rax; addq %rax, %rdx
	# Or even simpler, just add 8*m.
	# Let me use a different approach: keep a separate pointer arithmetic.
	
	# Let me redo the pointer advance:
	# A advances by m * 8 bytes
	# We can do: movq %rdi, %rax; imulq $8, %rax; addq %rax, %rdx
	# But that's 3 instructions. Alternatively, we can use a scaled add.
	# Actually, in x86-64, we can't directly do add with a scale in the base.
	# Let's just do it explicitly.
	
	# Hmm, let me restructure. Let me use r12 for the A pointer advance.
	# Actually, let me just use:
	#   lea (%rdx, %rdi, 8), %rdx  -- this works in x86-64!
	# Yes, lea with a scaled index is valid.
	
	lea (%rdx, %rdi, 8), %rdx   # A += m * 8
	addq $8, %r8                # q += 8
	addq $8, %r10               # r += 8
	decq %rsi                   # n--
	jnz .main_loop
	
.done:
	vzeroupper
	ret

	.size bicg, .-bicg
