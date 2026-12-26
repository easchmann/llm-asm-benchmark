	.text
	.globl	blend_product
	.type	blend_product, @function
	.p2align	4

blend_product:
	# Arguments:
	#   rdi = P, rsi = U, xmm0 = s, rdx = V
	#   rcx = rows, xmm1 = t, r8 = cols, r9 = inner

	pushq	%rbx
	pushq	%rbp
	pushq	%r13
	pushq	%r15

	movq	%rsi, %r13		# Preserve the base address of U.
	movq	%rcx, %r15		# rows
	movq	%r8, %rbx		# cols
	movq	%r9, %rbp		# inner

	movq	%r15, %r10
	shlq	$3, %r10		# Byte stride between columns of U.

	# Replicate s and t in all four lanes of YMM registers.
	vmovddup	%xmm0, %xmm2
	vinsertf128	$1, %xmm2, %ymm2, %ymm2
	vmovddup	%xmm1, %xmm3
	vinsertf128	$1, %xmm3, %ymm3, %ymm3

.Lcolumn_loop:
	movq	%r13, %rsi		# Start U at row zero for this column.
	movq	%r15, %rcx		# Number of rows still to process.

.Lrow_loop:
	cmpq	$4, %rcx
	jb	.Lscalar_tail_test

	# Compute four dot products, one in each vector lane:
	#   acc[lane] = sum_k U[i+lane,k] * V[k,j].
	movq	%rsi, %r8
	movq	%rdx, %r9
	movq	%rbp, %r11
	vxorpd	%ymm4, %ymm4, %ymm4

.Lvector_inner_loop:
	vbroadcastsd	(%r9), %ymm5
	vmovupd	(%r8), %ymm6
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4

	addq	%r10, %r8
	addq	$8, %r9
	decq	%r11
	jnz	.Lvector_inner_loop

	# P[i:i+4,j] = t * P[i:i+4,j] + s * acc.
	vmulpd	(%rdi), %ymm3, %ymm5
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdi)

	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rcx
	jmp	.Lrow_loop

.Lscalar_tail_test:
	testq	%rcx, %rcx
	jz	.Lcolumn_done

.Lscalar_row_loop:
	# Scalar dot product for one remaining row.
	movq	%rsi, %r8
	movq	%rdx, %r9
	movq	%rbp, %r11
	vxorpd	%xmm4, %xmm4, %xmm4

.Lscalar_inner_loop:
	vmovsd	(%r8), %xmm5
	vmulsd	(%r9), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

	addq	%r10, %r8
	addq	$8, %r9
	decq	%r11
	jnz	.Lscalar_inner_loop

	vmulsd	(%rdi), %xmm3, %xmm5
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%rdi)

	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jnz	.Lscalar_row_loop

.Lcolumn_done:
	# Advance V to its next column. P already points to its next column.
	leaq	(%rdx,%rbp,8), %rdx
	decq	%rbx
	jnz	.Lcolumn_loop

	vzeroupper
	popq	%r15
	popq	%r13
	popq	%rbp
	popq	%rbx
	ret

	.size	blend_product, .-blend_product
	.section	.note.GNU-stack,"",@progbits
