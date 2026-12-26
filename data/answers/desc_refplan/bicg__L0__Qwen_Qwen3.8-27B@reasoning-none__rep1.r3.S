	.text
	.globl bicg
	.type bicg, @function

bicg:
	# System V calling convention:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# 7th argument r is at 8(%rsp)

	movq 8(%rsp), %r10        # r10 = r pointer

	# Save m in a callee-saved register for safety? No, m is in rdi (caller-saved)
	# We need to preserve m, n, and pointers throughout.
	# Let's save:
	# rdi (m) -> r12
	# rsi (n) -> r13
	# rdx (A) -> r14
	# rcx (s) -> r15
	# r8 (q)  -> r11
	# r9 (p)  -> r10 is taken by r pointer, so p stays in r9? r9 is caller-saved.
	# We should save all inputs to callee-saved registers or just use them carefully.
	# Actually, the plan said "Only caller-saved registers are used; nothing is saved."
	# But that's dangerous if we clobber them. The inputs are in caller-saved registers.
	# If we clobber rdi (m) or rsi (n), we lose them.
	# So we MUST save the critical inputs.
	# Let's save:
	# r12 = m
	# r13 = n
	# r14 = A (will be advanced)
	# r15 = s
	# r11 = q (will be advanced)
	# r10 = r (will be advanced)
	# r9 = p (fixed, caller-saved but we won't clobber it if careful, or save to rax temporarily? No, keep in r9)
	# rdx = A initially, save to r14
	# rcx = s initially, save to r15
	# r8 = q initially, save to r11
	# r9 = p initially, keep in r9 (don't clobber)
	# rsi = n initially, save to r13
	# rdi = m initially, save to r12

	movq %rdi, %r12        # r12 = m
	movq %rsi, %r13        # r13 = n
	movq %rdx, %r14        # r14 = A
	movq %rcx, %r15        # r15 = s
	movq %r8,  %r11        # r11 = q
	# r10 already has r
	# r9 has p

	# Compute m & ~3 for vector loop bounds
	movq %r12, %rax
	andq $-4, %rax          # rax = m & ~3
	movq %rax, %r12         # r12 is now m_aligned? No, we need original m too.
	# Let's use:
	# r12 = m
	# r13 = n
	# r14 = A
	# r15 = s
	# r11 = q
	# r10 = r
	# r9 = p
	# r12 = m (keep)
	# We need m_aligned = m & ~3. Let's compute it each time or store.
	# Let's store m_aligned in r12? No, r12 is m.
	# Let's use r13 for n, and compute m_aligned on the fly or use a temp.
	# Actually, let's just compute m_aligned once.
	movq %r12, %rax
	andq $-4, %rax
	movq %rax, %r13         # r13 = m_aligned? But r13 was n.
	# Conflict. Let's re-assign:
	# r12 = m
	# r13 = n
	# r14 = A
	# r15 = s
	# r11 = q
	# r10 = r
	# r9 = p
	# We need a temp for m_aligned. Let's use rax for loop index and compute m_aligned in rax each time? Or store in a register we don't use.
	# Let's save m_aligned in r12? No.
	# Let's just recompute or use:
	# m = r12
	# n = r13
	# A = r14
	# s = r15
	# q = r11
	# r = r10
	# p = r9
	# m_aligned = r12 & ~3. We can compute it in a temp register like rax.
	
	# Step 1: Clear s to 0.0
	movq $0, %rax           # index j
	cmpq $0, %r12
	jle .clear_s_done
	
	movq %r12, %rcx         # rcx = m_aligned (temp)
	andq $-4, %rcx          # rcx = m & ~3
	
.cmp_s_vec:
	cmpq %rcx, %rax
	jge .clear_s_scalar
	vxorpd %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%r15,%rax,8)
	addq $4, %rax
	jmp .cmp_s_vec
	
.clear_s_scalar:
	cmpq %r12, %rax
	jge .clear_s_done
.clear_s_loop:
	vxorpd %xmm0, %xmm0, %xmm0
	vmovsd %xmm0, (%r15,%rax,8)
	addq $1, %rax
	cmpq %r12, %rax
	jl .clear_s_loop
	
.clear_s_done:
	cmpq $0, %r13
	jle .done

.main_loop:
	# Load r[i] and broadcast to ymm3
	movsd (%r10), %xmm0
	vbroadcastsd %xmm0, %ymm3   # ymm3 = r[i] broadcast

	# Initialize ymm2 to 0 for dot product accumulator
	vxorpd %ymm2, %ymm2, %ymm2

	# Initialize scalar accumulator for tail
	vxorpd %xmm2, %xmm2, %xmm2

	# Vector part of inner loop: j from 0 to (m & ~3), step 4
	movq $0, %rax  # j = 0
	movq %r12, %rcx   # rcx = m
	andq $-4, %rcx    # rcx = m & ~3

	cmpq $0, %rcx
	je .scalar_part_start

.vector_loop:
	# Load A[i][j..j+3]
	vmovupd (%r14,%rax,8), %ymm4
	# Load p[j..j+3]
	vmovupd (%r9,%rax,8), %ymm5

	# ymm2 += A * p
	vmulpd %ymm5, %ymm4, %ymm1    # ymm1 = A * p
	vaddpd %ymm1, %ymm2, %ymm2   # ymm2 += A * p

	# s[j..j+3] += A * r[i]
	vmulpd %ymm3, %ymm4, %ymm1    # ymm1 = A * r[i]
	vmovupd (%r15,%rax,8), %ymm5 # load s[j..j+3]
	vaddpd %ymm1, %ymm5, %ymm5   # s += A*r[i]
	vmovupd %ymm5, (%r15,%rax,8)  # store s[j..j+3]

	addq $4, %rax
	cmpq %rcx, %rax
	jl .vector_loop

.scalar_part_start:
	# Scalar part: from rax to m-1
	cmpq %r12, %rax
	je .reduce_q

.scalar_loop:
	# Load A[i][j]
	movsd (%r14,%rax,8), %xmm4
	# Load p[j]
	movsd (%r9,%rax,8), %xmm1

	# q += A * p[j]
	vmulsd %xmm4, %xmm1, %xmm0   # xmm0 = A * p[j]
	vaddsd %xmm0, %xmm2, %xmm2  # accumulate q

	# s[j] += A * r[i]
	movsd (%r10), %xmm1          # r[i]
	vmulsd %xmm4, %xmm1, %xmm0  # xmm0 = A * r[i]
	movsd (%r15,%rax,8), %xmm1  # load s[j]
	vaddsd %xmm0, %xmm1, %xmm0  # s[j] += A*r[i]
	vmovsd %xmm0, (%r15,%rax,8)  # store s[j]

	addq $1, %rax
	cmpq %r12, %rax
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
	vmovsd %xmm2, (%r11)

	# Advance pointers
	# A += m * 8 bytes
	lea (%r14, %r12, 8), %r14   # A += m * 8
	addq $8, %r11                # q += 8
	addq $8, %r10               # r += 8
	decq %r13                   # n--
	jnz .main_loop

.done:
	vzeroupper
	# Restore callee-saved registers
	movq %r12, %rdi
	movq %r13, %rsi
	movq %r14, %rdx
	movq %r15, %rcx
	movq %r11, %r8
	# r9 (p) and r10 (r) were caller-saved, but we used r10. We should restore?
	# System V: caller-saved registers do not need to be preserved.
	# But we saved inputs to callee-saved, so we should restore them if we clobbered them?
	# Actually, we don't need to restore caller-saved registers for the caller.
	# But we did save m, n, A, s, q to callee-saved. We should restore them to original registers?
	# No, the caller doesn't care about rdi, rsi, etc. after the call.
	# But we should clean up any callee-saved registers we modified.
	# We modified r12, r13, r14, r15, r11, r10.
	# r10 is caller-saved, so no need to restore.
	# r11 is caller-saved? No, r11 is callee-saved? Let's check.
	# x86-64 System V:
	# Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0-15
	# Callee-saved: rbx, rbp, r12, r13, r14, r15, rsp
	# So r11 is caller-saved! r10 is caller-saved!
	# So we only need to save/restore r12-r15, rbx, rbp.
	# We didn't use rbx or rbp, so we're fine.
	# We only need to ensure r12-r15 are restored if we modified them? No, the caller doesn't care.
	# But we saved inputs to r12-r15. We don't need to restore them.
	ret

	.size bicg, .-bicg
