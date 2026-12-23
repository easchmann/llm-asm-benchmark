	.text
	.globl bicg
	.type bicg, @function

bicg:
	# System V calling convention:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# 7th argument r is at 8(%rsp)
	
	movq 8(%rsp), %r10        # r10 = r pointer
	
	# Save n in r11 (callee-saved) to avoid issues
	movq %rsi, %r11           # r11 = n
	
	# Compute m & -4 for vector alignment
	movq %rdi, %rax
	andq $-4, %rax             # rax = m & ~3 (largest multiple of 4 <= m)
	
	# Step 1: Clear s to 0.0
	# s has m doubles
	movq $0, %rcx             # j = 0 (use rcx as index, we'll use a different register for s pointer)
	# Actually, let's use r12 for s pointer and r13 for index
	# Wait, we need to be careful. Let me restructure.
	
	# Let me use: r12 = s pointer, r13 = p pointer (already in r9)
	# Actually r9 = p, rcx = s. Let me keep rcx = s.
	# For the clearing loop, use rax as index.
	
	movq $0, %rax             # index j
	cmpq $0, %rdi
	jle .clear_s_done
	
	# Vector part: clear 4 doubles at a time while j < (m & ~3)
	cmpq %rax, %rax           # j starts at 0
	# Load m & ~3 into a register
	movq %rdi, %r11           # r11 = m
	andq $-4, %r11            # r11 = m & ~3
	
.cmp_s_vec:
	cmpq %r11, %rax
	jge .clear_s_scalar
	vxorpd %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%rcx,%rax,8)
	addq $4, %rax
	jmp .cmp_s_vec
	
.clear_s_scalar:
	cmpq %rdi, %rax
	jge .clear_s_done
.vxor_sd:
	vxorpd %xmm0, %xmm0, %xmm0
	vmovsd %xmm0, (%rcx,%rax,8)
	addq $1, %rax
	cmpq %rdi, %rax
	jl .vxor_sd
	
.clear_s_done:
	# Check if n > 0
	movq 8(%rsp), %r10        # reload r pointer (was in r10 but let's be safe)
	cmpq $0, %rsi
	jle .done
	
	# Main loop: for each row i
	# rsi = n (rows remaining)
	# rdx = A (current row pointer)
	# r8 = q (current q element pointer)
	# r10 = r (current r element pointer)
	# rcx = s (fixed)
	# r9 = p (fixed)
	# rdi = m (fixed)
	
	# Precompute row advance: m * 8
	# We'll use lea with scaling in the main loop
	
.main_loop:
	# For row i:
	# Load r[i] and broadcast to ymm3
	movsd (%r10), %xmm0
	vbroadcastsd %xmm0, %ymm3   # ymm3 = r[i] broadcast
	
	# Initialize ymm2 to 0 for dot product accumulator
	vxorpd %ymm2, %ymm2, %ymm2
	
	# Initialize scalar accumulator for tail
	vxorpd %xmm2, %xmm2, %xmm2
	
	# Vector part of inner loop: j from 0 to (m & ~3), step 4
	movq $0, %rax  # j = 0
	movq %rdi, %r11   # r11 = m & ~3
	andq $-4, %r11
	
	je .scalar_part_start   # if m < 4, skip vector part
	cmpq $0, %r11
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
	# Reduce ymm2 to scalar
	# ymm2 = [a0, a1, a2, a3]
	# Extract high 128 bits: xmm1 = [a2, a3]
	vextractf128 $1, %ymm2, %xmm1
	# Add: xmm2_low = [a0, a1] + [a2, a3]
	vaddpd %xmm1, %xmm2, %xmm2   # xmm2 = [a0+a2, a1+a3]
	
	# Now add the two doubles in xmm2
	vshufpd $0x01, %xmm2, %xmm2, %xmm1
	vaddsd %xmm1, %xmm2, %xmm2   # xmm2 = [a0+a1+a2+a3, ...]
	
	# Store q[i] = xmm2
	vmovsd %xmm2, (%r8)
	
	# Advance pointers
	# A += m * 8 bytes
	# We can do: lea (%rdx, %rdi, 8), %rdx
	lea (%rdx, %rdi, 8), %rdx   # A += m * 8
	addq $8, %r8                # q += 8
	addq $8, %r10               # r += 8
	decq %rsi                   # n--
	jnz .main_loop
	
.done:
	vzeroupper
	ret

	.size bicg, .-bicg
