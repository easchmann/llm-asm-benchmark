	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rax = n rounded down to a multiple of four.
	movq	%rdi, %rax
	andq	$-4, %rax

	# r10 = row index i; r9 initially points to row zero of A.
	xorl	%r10d, %r10d

.Lrow_loop:
	# Accumulate A[i][:] * y_1 in ymm2 and broadcast y_2[i].
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r8,%r10,8), %ymm3

	xorl	%r11d, %r11d
	testq	%rax, %rax
	je	.Lreduce_dot

.Lvector_loop:
	# ymm0 = A[i][j..j+3].
	vmovupd	(%r9,%r11,8), %ymm0

	# Accumulate four lanes of the dot product with y_1.
	vmovupd	(%rcx,%r11,8), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2

	# Add this row's contributions to x2[j..j+3].
	vmulpd	%ymm3, %ymm0, %ymm4
	vmovupd	(%rdx,%r11,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)

	addq	$4, %r11
	cmpq	%rax, %r11
	jl	.Lvector_loop

.Lreduce_dot:
	# Reduce the four double-precision lanes to xmm2[0].
	vextractf128	$1, %ymm2, %xmm0
	vaddpd	%xmm0, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2

	# Handle the remaining zero to three columns.
	cmpq	%rdi, %r11
	jge	.Lupdate_x1

.Lscalar_loop:
	vmovsd	(%r9,%r11,8), %xmm0

	# Add A[i][j] * y_1[j] to the row dot product.
	vmulsd	(%rcx,%r11,8), %xmm0, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	# x2[j] += A[i][j] * y_2[i].
	vmulsd	%xmm3, %xmm0, %xmm0
	vaddsd	(%rdx,%r11,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%r11,8)

	incq	%r11
	cmpq	%rdi, %r11
	jl	.Lscalar_loop

.Lupdate_x1:
	# x1[i] += dot(A[i][:], y_1).
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%r10,8)

	# Advance to the next row of A.
	leaq	(%r9,%rdi,8), %r9
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
