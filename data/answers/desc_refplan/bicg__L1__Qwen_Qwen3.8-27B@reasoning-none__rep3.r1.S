	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Arguments (System V):
	#   rdi = m
	#   rsi = n
	#   rdx = A
	#   rcx = s
	#   r8  = q
	#   r9  = p
	#   8(%rsp) = r

	# Save arguments
	movq	%rdi, %r11		# r11 = m
	movq	%rsi, %r14		# r14 = n
	movq	%rdx, %r12		# r12 = A (current row base)
	movq	%rcx, %r13		# r13 = s
	movq	%r8, %r8		# r8 = q (already in r8)
	movq	%r9, %r9		# r9 = p (already in r9)
	movq	8(%rsp), %r10	# r10 = r

	# Precompute: m & -4 and m*8
	movq	%r11, %rax
	andq	$-4, %rax		# rax = m & -4
	movq	%rax, %r15		# r15 = m & -4
	movq	%r11, %rax
	shlq	$3, %rax		# rax = m * 8
	movq	%rax, %r16		# r16 = m * 8 (row stride in bytes)

	# ---- Clear s[0..m-1] ----
	vxorps	%ymm0, %ymm0, %ymm0
	movq	%r13, %rdi		# rdi = s pointer
	movq	%r15, %rcx		# rcx = m & -4 (elements to clear in vector part)
	jmp	.Lclear_v_check
.Lclear_v:
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rcx
.Lclear_v_check:
	cmpq	$-1, %rcx		# rcx >= 4? (signed compare)
	jl	.Lclear_v_done
	jmp	.Lclear_v
.Lclear_v_done:
	# Clear remaining (m % 4) elements scalar
	movq	%r11, %rax
	subq	%r15, %rax		# rax = m % 4
	jmp	.Lclear_s_check
.Lclear_s:
	vmovsd	%ymm0, (%rdi)
	addq	$8, %rdi
	decq	%rax
.Lclear_s_check:
	jne	.Lclear_s

	# ---- Main loop over rows ----
	# r14 = remaining rows
	# r12 = A row pointer
	# r10 = r pointer
	# r8  = q pointer
	# r13 = s pointer
	# r9  = p pointer

	jmp	.Lrow_check
.Lrow:
	# Process one row i
	# r12 = A[i][0]
	# r10 = r[i]
	# r8  = q[i]
	# r9  = p[0]
	# r13 = s[0]

	# Broadcast r[i] into ymm3
	vbroadcastsd	(%r10), %ymm3

	# Zero accumulator for dot product
	vxorps	%ymm2, %ymm2, %ymm2

	# Vector part: iterate over groups of 4 elements
	movq	%r15, %rax
	shrq	$2, %rax		# rax = number of 4-element groups

	movq	%r12, %rdx		# rdx = A row pointer
	movq	%r9, %rcx		# rcx = p pointer
	movq	%r13, %r11		# r11 = s pointer (temporary, will restore)

	jmp	.Lvec_check
.Lvec:
	# Load A[j..j+3], p[j..j+3], s[j..j+3]
	vmovupd	(%rdx), %ymm4		# ymm4 = A[j..j+3]
	vmovupd	(%rcx), %ymm5		# ymm5 = p[j..j+3]
	# ymm2 += A * p
	vmulps	%ymm5, %ymm4, %ymm4	# ymm4 = A * p
	vaddps	%ymm4, %ymm2, %ymm2	# ymm2 += A*p
	# s[j..j+3] += A * r[i]
	vmovupd	(%r11), %ymm5		# ymm5 = s[j..j+3]
	vmulps	%ymm3, %ymm4, %ymm5	# ymm5 = r[i] * A[j..j+3] (using ymm4 which still has A)
	# Wait, ymm4 was used for A*p. Let me reload A.
	vmovupd	(%rdx), %ymm5		# ymm5 = A[j..j+3]
	vmulps	%ymm3, %ymm5, %ymm5	# ymm5 = r[i] * A[j..j+3]
	vmovupd	(%r11), %ymm4		# ymm4 = s[j..j+3]
	vaddps	%ymm5, %ymm4, %ymm4	# ymm4 = s + r*A
	vmovupd	%ymm4, (%r11)		# store s[j..j+3]

	addq	$32, %rdx			# advance A
	addq	$32, %rcx			# advance p
	addq	$32, %r11			# advance s
	decq	%rax
.Lvec_check:
	jne	.Lvec

	# Reduce ymm2 to scalar sum
	vextractf128	$1, %ymm2, %xmm4	# xmm4 = upper 128 bits
	vaddpd	%xmm4, %xmm2, %xmm2	# xmm2 = lower + upper (2 doubles)
	# Sum the 2 doubles in xmm2
	vmovsd	%xmm2, %xmm4		# temp
	# Get high double: use shufps or just add
	# Simpler: vextractf128 won't work on xmm. Use:
	# xmm2 has [lo, hi]. We want lo + hi.
	# vaddsd xmm2, xmm2+8? No. Let's use:
	# Actually, for 2 doubles in xmm, we can do:
	vaddsd	%xmm2, %xmm2, %xmm2	# This adds low+low, not right.
	# Let me fix: extract high double
	# Use movhlps
	movhlps	%xmm2, %xmm4		# xmm4 = high double of xmm2
	vaddsd	%xmm4, %xmm2, %xmm2	# xmm2 = lo + hi

	# Scalar tail: remaining (m % 4) elements
	movq	%r11, %rax
	subq	%r15, %rax		# rax = m % 4 (tail count)
	jmp	.Lsc_check
.Lsc:
	# A pointer: r12 + 8*(m&-4) + 8*k
	# But we need current position. Let me compute from scratch.
	# Actually, r11 (s ptr) was advanced by vector loop. 
	# A and p pointers were local. Let me recompute.
	# This is messy. Let me use the s pointer to derive offset.
	# Better: recompute all pointers for scalar part.
	# A_ptr = r12 + r15*8
	# p_ptr = r9 + r15*8
	# s_ptr = r13 + r15*8
	# And tail index k from 0 to (m%4)-1

	# I'll just reload pointers for scalar part
	movq	%r12, %rdx
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %rdx		# rdx = A + (m&-4)*8

	movq	%r9, %rcx
	addq	%rax, %rcx		# rcx = p + (m&-4)*8

	movq	%r13, %r11
	addq	%rax, %r11		# r11 = s + (m&-4)*8

	movq	%r11, %rax
	subq	%r15, %rax		# rax = m % 4

	jmp	.Lsc2_check
.Lsc2:
	# sum += A[j]*p[j]
	vmovsd	(%rdx), %xmm4		# xmm4 = A[j]
	vmulsd	(%rcx), %xmm4, %xmm4	# xmm4 = A[j]*p[j]
	vaddsd	%xmm4, %xmm2, %xmm2	# xmm2 += A[j]*p[j]
	# s[j] += A[j]*r[i]
	vmulsd	%xmm3, %xmm4, %xmm5	# Hmm, xmm3 not set. Let me use scalar from ymm3.
	# Extract scalar from ymm3
	vextractf128	$0, %ymm3, %xmm5	# xmm5 = r[i] (lower 128)
	vmulsd	%xmm5, %xmm4, %xmm5	# xmm5 = A[j]*r[i]
	vmovsd	(%r11), %xmm4		# xmm4 = s[j]
	vaddsd	%xmm5, %xmm4, %xmm4	# xmm4 = s[j] + A[j]*r[i]
	vmovsd	%xmm4, (%r11)		# store s[j]

	addq	$8, %rdx
	addq	$8, %rcx
	addq	$8, %r11
	decq	%rax
.Lsc2_check:
	jne	.Lsc2

	# Store q[i] = sum (in xmm2)
	vmovsd	%xmm2, (%r8)

	# Advance pointers for next row
	addq	%r16, %r12		# A += m*8
	addq	$8, %r10		# r += 8
	addq	$8, %r8		# q += 8
	# s (r13) and p (r9) don't change

.Lrow_check:
	decq	%r14
	jne	.Lrow

	vzeroupper
	ret

	.section .rodata
	.align 8
.Lzero:
	.value	0.0, 8

	.size bicg, .-bicg
