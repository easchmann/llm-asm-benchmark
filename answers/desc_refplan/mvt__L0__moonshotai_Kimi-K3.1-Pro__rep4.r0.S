	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rax = n rounded down to a multiple of four.
	movq	%rdi, %rax
	andq	$-4, %rax

	xorl	%r10d, %r10d		# i = 0

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# Four-lane x1 dot-product accumulator.
	vbroadcastsd	(%r8,%r10,8), %ymm3	# y_2[i] in all lanes.

	xorl	%r11d, %r11d		# j = 0

.Lvector_test:
	cmpq	%rax, %r11
	jae	.Lreduce

	# Load four adjacent elements of row i of A.
	vmovupd	(%r9,%r11,8), %ymm4

	# Accumulate A[i][j..j+3] * y_1[j..j+3].
	vmovupd	(%rcx,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	# x2[j..j+3] += A[i][j..j+3] * y_2[i].
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	(%rdx,%r11,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)

	addq	$4, %r11
	jmp	.Lvector_test

.Lreduce:
	# Reduce the four double-precision lanes to xmm2[0].
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

.Lscalar_test:
	cmpq	%rdi, %r11
	jge	.Lfinish_row

	# Scalar tail for both products.
	vmovsd	(%r9,%r11,8), %xmm4	# A[i][j]

	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rdx,%r11,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%r11,8)

	incq	%r11
	jmp	.Lscalar_test

.Lfinish_row:
	# Add this row's contribution to the initial x1[i].
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%r10,8)

	# Advance A by one row (8*n bytes).
	leaq	(%r9,%rdi,8), %r9
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
