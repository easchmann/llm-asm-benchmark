	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# Arguments:
	#   rdi = n, xmm0 = alpha, xmm1 = beta
	#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4
	xorl	%r10d, %r10d		# r10 = i

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# vector partial sums for tmp[i]
	vxorpd	%ymm3, %ymm3, %ymm3	# vector partial sums for y[i]
	xorl	%r11d, %r11d		# r11 = j

	# Accumulate four columns per iteration.
	.p2align 4
.Lvector_loop:
	cmpq	%rax, %r11
	jae	.Lreduce

	vmovupd	(%r8,%r11,8), %ymm4
	vmulpd	(%rsi,%r11,8), %ymm4, %ymm5
	vmulpd	(%rdx,%r11,8), %ymm4, %ymm6
	vaddpd	%ymm5, %ymm2, %ymm2
	vaddpd	%ymm6, %ymm3, %ymm3

	addq	$4, %r11
	jmp	.Lvector_loop

.Lreduce:
	# Horizontally reduce the four partial sums for each matrix.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3

	# Handle the remaining zero to three columns.
	.p2align 4
.Lscalar_loop:
	cmpq	%rdi, %r11
	jae	.Lfinish_row

	vmovsd	(%r8,%r11,8), %xmm4
	vmulsd	(%rsi,%r11,8), %xmm4, %xmm5
	vmulsd	(%rdx,%r11,8), %xmm4, %xmm6
	vaddsd	%xmm5, %xmm2, %xmm2
	vaddsd	%xmm6, %xmm3, %xmm3

	incq	%r11
	jmp	.Lscalar_loop

.Lfinish_row:
	# xmm2 = tmp[i], xmm3 = sum_j B[i,j] * x[j].
	vmovsd	%xmm2, (%rcx,%r10,8)

	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * accumulated y value
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)

	# Advance A and B by one row.
	leaq	(%rsi,%rdi,8), %rsi
	leaq	(%rdx,%rdi,8), %rdx

	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
