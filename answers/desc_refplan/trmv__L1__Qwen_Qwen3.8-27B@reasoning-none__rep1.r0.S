	.text
	.globl trmv
	.type trmv, @function
trmv:
	# System V: rdi=n, rsi=L, rdx=x, rcx=y
	# r12 = row pointer into L
	# r8  = i
	# r9  = j
	# r10 = i+1
	# r11 = r10 & -4
	# r13 = 8*n (row stride in bytes)

	movq	%rsi, %r12
	movq	%rdi, %r13
	shlq	$3, %r13		# r13 = 8*n

	movq	$0, %r8

.L_outer:
	cmpq	%r8, %rdi
	jae	.L_end

	leaq	(%, %r8, 1), %r10
	movq	%r10, %r11
	andq	$-4, %r11

	vxorps	%ymm0, %ymm0, %ymm0
	movq	$0, %r9

.L_vec:
	cmpq	%r11, %r9
	jge	.L_vec_end

	vmovupd	8(%r12,%r9,8), %ymm1
	vmovupd	(%rdx,%r9,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %r9
	jmp	.L_vec

.L_vec_end:
	vmovhps	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	vextractf128	$0, %ymm0, %xmm0
	vshufpd	$1, %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	movq	%r11, %r9

.L_scalar:
	cmpq	%r10, %r9
	jge	.L_scalar_end

	vmulsd	8(%r12,%r9,8), (%rdx,%r9,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$1, %r9
	jmp	.L_scalar

.L_scalar_end:
	vmovsd	%xmm0, 8(%rcx,%r8,8)

	addq	%r13, %r12
	addq	$1, %r8
	jmp	.L_outer

.L_end:
	vzeroupper
	ret

	.size trmv, .-trmv
