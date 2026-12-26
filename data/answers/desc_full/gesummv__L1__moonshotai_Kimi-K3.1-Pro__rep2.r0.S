	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# Arguments:
	#   rdi = n, xmm0 = alpha, xmm1 = beta
	#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

	# Preserve alpha and beta while xmm0/xmm1 are used as accumulators.
	vmovapd	%xmm0, %xmm8
	vmovapd	%xmm1, %xmm9

	# rax = largest multiple of 4 not exceeding n.
	movq	%rdi, %rax
	andq	$-4, %rax

	xorl	%r10d, %r10d		# r10 = row index i

.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	# Accumulator for A row
	vxorpd	%ymm1, %ymm1, %ymm1	# Accumulator for B row
	xorl	%r11d, %r11d		# r11 = column index j

.Lvector_loop:
	cmpq	%rax, %r11
	jae	.Lreduce

	vmovupd	(%r8,%r11,8), %ymm2	# x[j..j+3]

	vmovupd	(%rsi,%r11,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	vmovupd	(%rdx,%r11,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	addq	$4, %r11
	jmp	.Lvector_loop

.Lreduce:
	# Horizontally reduce the four lanes of the A accumulator.
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# Horizontally reduce the four lanes of the B accumulator.
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

.Lscalar_tail:
	cmpq	%rdi, %r11
	jae	.Lcombine

	vmovsd	(%r8,%r11,8), %xmm2

	vmovsd	(%rsi,%r11,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	vmovsd	(%rdx,%r11,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1

	incq	%r11
	jmp	.Lscalar_tail

.Lcombine:
	# tmp[i] = sum(A[i][j] * x[j])
	vmovsd	%xmm0, (%rcx,%r10,8)

	# y[i] = alpha * tmp[i] + beta * sum(B[i][j] * x[j])
	vmulsd	%xmm8, %xmm0, %xmm0
	vmulsd	%xmm9, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%r10,8)

	# Advance A and B to their next rows.
	movq	%rdi, %r11
	salq	$3, %r11
	addq	%r11, %rsi
	addq	%r11, %rdx

	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
