	.text
	.globl atax
	.type atax, @function
atax:
	# m in rdi, n in rsi, A in rdx, x in rcx, y in r8, tmp in r9

	# Save arguments (all caller-saved, but we need them as we modify some)
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A base
	movq	%rcx, %r15		# r15 = x base
	movq	%r8,  %r16		# r16 = y base
	movq	%r9,  %r17		# r17 = tmp base

	# ============================================================
	# Step 1: Compute tmp[i] = dot(A[i], x) for i = 0..m-1
	# ============================================================
	movq	$0, %r10			# r10 = i (row index)

.Lstep1_row:
	cmpq	%r12, %r10
	jge	.Lstep1_done

	# Row pointer: A + i*n*8
	movq	%r10, %rax
	imulq	%r13, %rax
	shlq	$3, %rax
	leaq	(%r14, %rax), %rbx		# rbx = &A[i][0]
	
	# Accumulator for dot product
	vxorpd	%ymm0, %ymm0, %ymm0
	
	# Vector part: n >> 2 groups of 4
	movq	%r13, %r11
	shrq	$2, %r11
	movq	%r11, %r18		# r18 = vector loop counter
	movq	%r15, %r19		# r19 = x pointer

.Lstep1_vec:
	testq	%r18, %r18
	jle	.Lstep1_scalar

	vmovupd	(%rbx), %ymm4
	vmovupd	(%r19), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rbx
	addq	$32, %r19
	decq	%r18
	jmp	.Lstep1_vec

.Lstep1_scalar:
	# Remaining n & 3 elements
	movq	%r13, %rax
	andq	$3, %rax

.Lstep1_scalar_loop:
	testq	%rax, %rax
	jle	.Lstep1_horiz

	vmovupd	(%rbx), %xmm4
	vmovupd	(%r19), %xmm5
	vmulpd	%xmm5, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	addq	$8, %rbx
	addq	$8, %r19
	decq	%rax
	jmp	.Lstep1_scalar_loop

.Lstep1_horiz:
	# Sum 4 lanes of ymm0: [a0, a1, a2, a3]
	# ymm0 = [a0, a1, a2, a3] (little-endian: low = element 0)
	vextractf128	$1, %ymm0, %xmm1		# xmm1 = [a2, a3]
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [a0+a2, a1+a3]
	# Now we need to sum the two lanes of xmm0
	# Use shufpd or just add the two elements
	vmovhpd	%xmm0, %xmm1			# xmm1 = [a1+a3, a1+a3] (broadcast upper)
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 = [a0+a2+a1+a3, ...]
	
	# Store to tmp[i]
	vmovsd	%xmm0, (%r17)
	
	# Advance
	addq	$8, %r17
	incq	%r10
	jmp	.Lstep1_row

.Lstep1_done:
	# Reset tmp pointer to base
	movq	%r12, %rax
	shlq	$3, %rax
	subq	%rax, %r17		# r17 = tmp base again

	# ============================================================
	# Step 2: y[j] = sum_i A[i][j] * tmp[i] for j = 0..n-1
	# ============================================================
	
	# Zero y
	movq	%r13, %r10			# r10 = j counter for zeroing

.Lstep2_zero:
	testq	%r10, %r10
	jle	.Lstep2_zero_done
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%r16)
	addq	$8, %r16
	decq	%r10
	jmp	.Lstep2_zero

.Lstep2_zero_done:
	# Reset y pointer to base
	movq	%r13, %rax
	shlq	$3, %rax
	subq	%rax, %r16		# r16 = y base

	# For each row i, compute y[j] += A[i][j] * tmp[i]
	movq	$0, %r10			# r10 = i (row index)

.Lstep2_outer:
	cmpq	%r12, %r10
	jge	.Lstep2_done

	# Row pointer
	movq	%r10, %rax
	imulq	%r13, %rax
	shlq	$3, %rax
	leaq	(%r14, %rax), %rbx		# rbx = &A[i][0]
	
	# Load tmp[i] and broadcast to all 4 lanes
	vmovsd	(%r17), %xmm5
	vbroadcastsd	%xmm5, %ymm5		# ymm5 = [tmp[i], tmp[i], tmp[i], tmp[i]]
	
	# Vector part: process n>>2 groups of 4
	movq	%r13, %r11
	shrq	$2, %r11
	movq	%r11, %r18			# r18 = vector loop counter
	movq	%r16, %r19			# r19 = y pointer

.Lstep2_vec:
	testq	%r18, %r18
	jle	.Lstep2_scalar

	vmovupd	(%rbx), %ymm4
	vmulpd	%ymm5, %ymm4, %ymm4
	vmovupd	(%r19), %ymm6
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, (%r19)
	addq	$32, %rbx
	addq	$32, %r19
	decq	%r18
	jmp	.Lstep2_vec

.Lstep2_scalar:
	# Remaining n & 3 elements
	movq	%r13, %rax
	andq	$3, %rax

.Lstep2_scalar_loop:
	testq	%rax, %rax
	jle	.Lstep2_endrow

	vmovsd	(%rbx), %xmm4
	vmulsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r19), %xmm6
	vaddsd	%xmm4, %xmm6, %xmm6
	vmovsd	%xmm6, (%r19)
	addq	$8, %rbx
	addq	$8, %r19
	decq	%rax
	jmp	.Lstep2_scalar_loop

.Lstep2_endrow:
	addq	$8, %r17			# next tmp[i]
	incq	%r10
	jmp	.Lstep2_outer

.Lstep2_done:
	vzeroupper
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
