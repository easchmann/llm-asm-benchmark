	.globl mvt
	.text

mvt:
	# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
	movq	%rdi, %r11		# r11 = n
	movq	%r11, %r13
	salq	$3, %r13		# r13 = n * 8 (row stride in bytes)
	leaq	(%r9), %rbx		# rbx = A (current row pointer)
	xorq	%rax, %rax		# rax = i (row index)

.Louter:
	# Load y_2[i] and broadcast
	movsd	(%r8,%rax,8), %xmm4
	vbroadcastsd %xmm4, %ymm4

	# Zero dot product accumulator
	vpxor	%ymm3, %ymm3, %ymm3

	# Zero tail scalar accumulator
	vpxor	%xmm5, %xmm5, %xmm5

	# Inner loop setup
	movq	%r11, %r12		# r12 = remaining elements
	xorq	%r10, %r10		# r10 = byte offset into row

.Linner:
	cmpq	$8, %r12
	jb	.Ltail

	# Load 8 doubles from A row
	vmovupd	(%rbx,%r10), %ymm0
	# Load 8 doubles from y_1
	vmovupd	(%rcx,%r10), %ymm1
	# Dot product partial: accumulate A * y_1
	vmulpd	%ymm1, %ymm0, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	# Scale row by y_2[i] and add to x2
	vmulpd	%ymm4, %ymm0, %ymm2
	vmovupd	(%rdx,%r10), %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%r10)

	addq	$64, %r10
	subq	$8, %r12
	jmp	.Linner

.Ltail:
	testq	%r12, %r12
	jz	.Lreduce

	Ltail_loop:
		# a = A[i*n + j]
		movsd	(%rbx,%r10), %xmm0
		# dot += a * y_1[j]
		movsd	(%rcx,%r10), %xmm1
		mulsd	%xmm1, %xmm0
		addsd	%xmm0, %xmm5
		# x2[j] += a * y_2[i]
		movsd	(%rbx,%r10), %xmm6
		mulsd	%xmm4, %xmm6
		movsd	(%rdx,%r10), %xmm1
		addsd	%xmm6, %xmm1
		movsd	%xmm1, (%rdx,%r10)

		addq	$8, %r10
		decq	%r12
		jnz	.Ltail_loop

.Lreduce:
	# Horizontal sum of ymm3 (8 doubles -> scalar)
	vextracti128 $1, %ymm3, %xmm0
	vaddpd	%xmm0, %xmm3, %xmm0
	vpslldq	$4, %xmm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpslldq	$2, %xmm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# Add tail contribution
	addsd	%xmm5, %xmm0

	# x1[i] += dot product
	movsd	(%rsi,%rax,8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%rsi,%rax,8)

	# Next row
	incq	%rax
	addq	%r13, %rbx
	cmpq	%r11, %rax
	jl	.Louter

	ret
