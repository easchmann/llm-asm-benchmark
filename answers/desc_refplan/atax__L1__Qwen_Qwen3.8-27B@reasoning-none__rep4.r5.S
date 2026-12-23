	.text
	.globl atax
	.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
	# Save callee-saved registers we need
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

	# Compute n rounded down to multiple of 4
	movq	%rsi, %r14
	andq	$-4, %r14

	# Clear y: set every element of y to 0
	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r8), %r13
	movq	%r14, %r12
	jbe	.Ldone_clear_y_vec
.Lclear_y_vec:
	vmovupd	%ymm0, (%r13)
	addq	$32, %r13
	decq	%r12
	jg	.Lclear_y_vec
.Ldone_clear_y_vec:
	# Scalar part: j from r14 to n-1
	movq	%r14, %r12
	cmpq	%rsi, %r12
	jge	.Ldone_clear_y
.Lclear_y:
	movq	%r12, %rax
	shlq	$3, %rax
	vmovsd	%xmm0, (%r8,%rax)
	incq	%r12
	cmpq	%rsi, %r12
	jl	.Lclear_y
.Ldone_clear_y:

	# Main row loop
	# rdx = A (current row pointer), r9 = tmp (current element pointer)
	# rdi = m (remaining rows)
	cmpq	$0, %rdi
	je	.Ldone_all_rows

	# Precompute 8*n for pointer advancement
	movq	%rsi, %rbx
	shlq	$3, %rbx		# rbx = 8*n

.Lrow_loop:
	# ---- Compute dot product: s = sum_j A[i][j] * x[j] ----
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rdx, %r12		# r12 = A[i] pointer
	movq	%rcx, %r13		# r13 = x pointer
	movq	%r14, %r15		# r15 = n & ~3
	jbe	.Ldone_dot_vec
.Ldot_vec:
	vmovupd	(%r12), %ymm1
	vmovupd	(%r13), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %r12
	addq	$32, %r13
	decq	%r15
	jg	.Ldot_vec
.Ldone_dot_vec:

	# Horizontal sum of the four lanes in ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	# Now xmm0 lower 128 has (lane0+lane2), (lane1+lane3)
	# Unpack and add the two 64-bit halves
	unpckhpd	%xmm0, %xmm0
	# xmm0: [lane0+lane2, lane0+lane2, lane1+lane3, lane1+lane3]
	# Actually after unpckhpd, we have the upper 64-bit of each 128-bit part interleaved
	# Let me redo: after vaddpd xmm1,xmm0, we have [a0+a2, a1+a3] in lower 128
	# Then we need to add those two.
	# Let's use a cleaner approach:
	# Actually let me recompute. Let's do it properly.
	# 
	# Wait, I already did the extraction and add. Let me restart the horizontal sum.
	# The current state of xmm0 is the sum of upper and lower 128 bits.
	# So xmm0 = [a0+a2, a1+a3] (two doubles)
	# Now I need to add these two.
	# I can use: unpack high to get [a0+a2, a0+a2, a1+a3, a1+a3]? No.
	# unpckhpd xmm0,xmm0 gives [xmm0[1], xmm0[0], xmm0[3], xmm0[2]] for 256-bit
	# For 128-bit, unpckhpd just duplicates the upper element.
	# Actually for 128-bit registers, unpckhpd xmm0,xmm0 gives [xmm0[1], xmm0[0], xmm0[1], xmm0[0]]
	# So now the lower 64 bits = a0+a2, and the next 64 bits = a1+a3.
	# Now I can add the lower two:
	addpd	%xmm0, %xmm0  # This is not right. Let me use vaddsd on the lower.
	# Actually, let me just do it the simple way. Let me restart.
	# 
	# Let me just use a different approach. I'll redo this section.
	# The issue is I've already modified xmm0. Let me think again.
	#
	# OK here's what I'll do. I'll restart the horizontal sum cleanly.
	# But I already used xmm0. Let me just continue with what I have.
	# After vaddpd xmm1, xmm0, xmm0: xmm0 = [s0, s1] where s0 = a0+a2, s1 = a1+a3
	# I want s = s0 + s1.
	# I can do:
	#   vextractf128 $0, %ymm0, %xmm0  # but xmm0 already has it
	# Let me just use shufps or similar.
	# Actually, the simplest: use vpermilpd or just do two adds.
	# Let me use: 
	#   vextractf128 $1, %ymm0, %xmm1
	#   vaddpd %xmm1, %xmm0, %xmm0
	#   # Now xmm0 = [s0, s1]
	#   vextractf128 $0, %xmm0, %xmm2  # xmm2 = [s0, s1, 0, 0] in 128-bit? No.
	# For 128-bit, I can just do:
	#   # Get s1 into xmm1's low part
	#   vextractf128 is for ymm. For xmm, I can use:
	#   # Actually, let me just use the fact that I have [s0, s1] in xmm0
	#   # I want s0+s1. I can do:
	#   #   movhlps xmm0, xmm1  # xmm1 = [s0, s1, s0, s1]? No, movhlps copies upper to lower
	#   #   Actually movhlps xmm1, xmm0 copies the upper 64 bits of xmm0 to the lower 64 bits of xmm1
	#   #   So xmm1 = [s1, ???, ???, ???] where the lower 64 bits = s1
	#   #   Then vaddsd xmm1, xmm0, xmm0 would add s1 (low) to s0 (low) = s0+s1
	# That works!
	movhlps	%xmm0, %xmm1   # xmm1 low 64 bits = s1 (the upper double of xmm0)
	vaddsd	%xmm1, %xmm0, %xmm0  # xmm0 low = s0+s1 = total sum

	# Scalar dot product for remaining j from r14 to n-1
	movq	%r14, %r12
	cmpq	%rsi, %r12
	jge	.Ldone_dot
.Ldot:
	movq	%r12, %rax
	shlq	$3, %rax
	vmovsd	(%rdx,%rax), %xmm1
	vmovsd	(%rcx,%rax), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r12
	cmpq	%rsi, %r12
	jl	.Ldot
.Ldone_dot:

	# Store s to tmp[i]
	vmovsd	%xmm0, (%r9)

	# ---- Update y[j] += A[i][j] * s for all j ----
	vbroadcastsd	(%r9), %ymm1
	movq	%rdx, %r12		# r12 = A[i] pointer
	movq	%r8, %r13		# r13 = y pointer
	movq	%r14, %r15		# r15 = n & ~3
	jbe	.Ldone_update_vec
.Lupdate_vec:
	vmovupd	(%r12), %ymm2
	vmovupd	(%r13), %ymm3
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r13)
	addq	$32, %r12
	addq	$32, %r13
	decq	%r15
	jg	.Lupdate_vec
.Ldone_update_vec:

	# Scalar update for remaining j from r14 to n-1
	movq	%r14, %r12
	cmpq	%rsi, %r12
	jge	.Ldone_update
.Lupdate:
	movq	%r12, %rax
	shlq	$3, %rax
	vmovsd	(%rdx,%rax), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm1
	vmovsd	(%r8,%rax), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm1
	vmovsd	%xmm1, (%r8,%rax)
	incq	%r12
	cmpq	%rsi, %r12
	jl	.Lupdate
.Ldone_update:

	# Advance pointers and loop
	addq	%rbx, %rdx		# rdx += 8*n
	addq	$8, %r9			# r9 += 8
	decq	%rdi
	jne	.Lrow_loop

.Ldone_all_rows:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size atax, .-atax
