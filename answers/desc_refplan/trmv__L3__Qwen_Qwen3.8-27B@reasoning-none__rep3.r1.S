	.file	"trmv.S"
	.text
	.globl	trmv
	.type	trmv, @function
	.p2align	4

trmv:
	push	%rbp
	push	%r15
	push	%r14
	push	%r13
	push	%r12
	push	%r11
	push	%r10
	push	%r9
	push	%r8

	# rdi = n, rsi = L, rdx = x, rcx = y
	mov	%rdi, %r15		# r15 = n
	mov	%rsi, %r14		# r14 = L
	mov	%rdx, %r13		# r13 = x
	mov	%rcx, %r12		# r12 = y
	mov	$0, %r8		# r8 = i (row index)

.Lrow_loop:
	cmp	%r15, %r8
	jge	.Lend

	# Compute scalar_start = (i+1) & ~3
	mov	%r8, %r9
	leaq	1(%r9), %r9		# r9 = i+1
	andq	$-4, %r9		# r9 = scalar_start

	# Number of vector groups = scalar_start / 4
	mov	%r9, %r10
	shr	$2, %r10		# r10 = vec_groups

	# L_row = L + i * n * 8
	mov	%r8, %rax
	mov	%r15, %rcx
	imul	%rax, %rcx		# rcx = i * n
	shlq	$3, %rcx		# rcx = i * n * 8
	leaq	(%r14, %rcx), %r11	# r11 = L_row pointer

	# x_row = x (base, will offset by scalar position)
	# We'll use r9 as x base pointer for scalar part later
	# For vector part, we process from column 0 to scalar_start-1

	# Clear accumulator
	vpxor	%ymm0, %ymm0, %ymm0

	# Vector loop: process vec_groups of 4 elements from column 0
	# L_row points to L[i][0], x is at x[0]
	mov	%r11, %r11		# r11 = L_row (already set)
	mov	%r13, %r13		# r13 = x (already set)

	mov	%r10, %r11		# r11 = vec_groups counter (we'll use it, but need L_row too)
	# Let me use different registers. Save L_row in r11, use r10 as counter.
	# Actually r11 already has L_row. Let me use r9 as counter? No, r9 has scalar_start.
	# Let me use r8 as counter? No, r8 is i.
	# Use a local counter. We have r10 as vec_groups.
	# Let me save L_row in r11 and use r10 as loop counter.

	# r11 = L_row, r13 = x, r10 = vec_groups
	# Loop:
.Lvec_loop:
	test	%r10, %r10
	jle	.Lvec_done
	vmovupd	(%r11), %ymm1
	vmulupd	(%r13), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %r11
	addq	$32, %r13
	decq	%r10
	jmp	.Lvec_loop
.Lvec_done:

	# Horizontal reduction of ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm0, %xmm1, %xmm1
	vpermilpd	$0x5, %xmm1, %xmm2
	vaddpd	%xmm1, %xmm2, %xmm1
	vextractf128	$0, %xmm1, %xmm1
	vunpcklpd	$0, %xmm1, %xmm1
	vmovapd	%xmm1, %xmm0	# Hmm, this is getting messy. Let me use a cleaner reduction.

	# Actually, let me just do it step by step:
	# ymm0 = [s0, s1, s2, s3]
	# High 128: s2, s3
	vextractf128	$1, %ymm0, %xmm1
	# xmm1 = [s2, s3], xmm0 = [s0, s1]
	vaddpd	%xmm1, %xmm0, %xmm0
	# xmm0 = [s0+s2, s1+s3]
	# Swap and add
	vunpckhpd	$xmm0, %xmm0, %xmm1
	# xmm1 = [s1+s3, s1+s3]
	vaddpd	%xmm0, %xmm1, %xmm0
	# xmm0 = [total, total]
	# Now xmm0[0] has the sum of vector part

	# Scalar loop: from column scalar_start to i
	# r9 = scalar_start
	# Number of elements = i - scalar_start + 1
	mov	%r8, %r10		# r10 = i
	subq	%r9, %r10		# r10 = i - scalar_start
	incq	%r10		# r10 = i - scalar_start + 1

	# L_scalar = L_row + scalar_start * 8
	# But L_row was advanced by vec_groups * 32 = scalar_start * 8, so L_row now points to column scalar_start
	# Wait, r11 was advanced in the vector loop. Let me check.
	# Initially r11 = L + i*n*8. After vec_groups iterations, r11 += vec_groups * 32 = (scalar_start/4)*32 = scalar_start*8.
	# So r11 now points to L[i][scalar_start]. Good.

	# x_scalar = x + scalar_start * 8
	# r13 was also advanced by vec_groups * 32 = scalar_start * 8, so r13 now points to x[scalar_start]. Good.

.Lscalar_loop:
	test	%r10, %r10
	jle	.Lscalar_done
	vmovlpd	(%r11), %xmm1
	vmulsd	(%r13), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %r11
	addq	$8, %r13
	decq	%r10
	jmp	.Lscalar_loop
.Lscalar_done:

	# Store y[i] = xmm0[0]
	mov	%r8, %rax
	shlq	$3, %rax
	vmovsd	%xmm0, (%r12, %rax)

	# Next row
	incq	%r8
	jmp	.Lrow_loop

.Lend:
	vzeroupper
	pop	%r8
	pop	%r9
	pop	%r10
	pop	%r11
	pop	%r12
	pop	%r13
	pop	%r14
	pop	%r15
	pop	%rbp
	ret
	.size	trmv, .-trmv
