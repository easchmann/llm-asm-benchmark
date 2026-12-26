	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# rdi = n, xmm0 = alpha, xmm1 = beta
	# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

	movq	%rdi, %r11
	shlq	$3, %r11		# r11 = size of one matrix row in bytes

	movq	%rdi, %rax
	andq	$-4, %rax
	shlq	$3, %rax		# rax = byte limit for 4-wide vector loop

	.p2align 4
.Lrow:
	xorl	%r10d, %r10d		# byte offset within current rows
	vxorpd	%ymm2, %ymm2, %ymm2	# four partial sums for A
	vxorpd	%ymm3, %ymm3, %ymm3	# four partial sums for B

	cmpq	%rax, %r10
	jae	.Lreduce

	.p2align 4
.Lvector_loop:
	vmovupd	(%r8,%r10), %ymm4
	vmulpd	(%rsi,%r10), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	(%rdx,%r10), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$32, %r10
	cmpq	%rax, %r10
	jb	.Lvector_loop

.Lreduce:
	# Reduce the four lanes of each dot product to a scalar.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	# Handle the remaining zero to three elements.
	cmpq	%r11, %r10
	jae	.Lfinish_row

	.p2align 4
.Lscalar_loop:
	vmovsd	(%r8,%r10), %xmm4
	vmulsd	(%rsi,%r10), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%rdx,%r10), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	addq	$8, %r10
	cmpq	%r11, %r10
	jb	.Lscalar_loop

.Lfinish_row:
	vmovsd	%xmm2, (%rcx)		# tmp[i]
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * dot(B[i], x)
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

	addq	%r11, %rsi
	addq	%r11, %rdx
	addq	$8, %rcx
	addq	$8, %r9
	decq	%rdi
	jnz	.Lrow

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
