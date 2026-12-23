	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rax = n rounded down to a multiple of four.
	movq	%rdi, %rax
	andq	$-4, %rax

	# r10 = row index i; r9 points to the current row of A.
	xorl	%r10d, %r10d

.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Ldone

	# Accumulate A[i,:] * y_1 in ymm2, and broadcast y_2[i].
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r8,%r10,8), %ymm3

	xorl	%r11d, %r11d

.Lvector_loop:
	cmpq	%rax, %r11
	jge	.Lreduce

	# ymm0 = A[i][j..j+3].
	vmovupd	(%r9,%r11,8), %ymm0

	# ymm2 += A[i][j..j+3] * y_1[j..j+3].
	vmovupd	(%rcx,%r11,8), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2

	# x2[j..j+3] += A[i][j..j+3] * y_2[i].
	vmulpd	%ymm3, %ymm0, %ymm0
	vmovupd	(%rdx,%r11,8), %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%r11,8)

	addq	$4, %r11
	jmp	.Lvector_loop

.Lreduce:
	# Reduce the four dot-product lanes to the low scalar of xmm2.
	vextractf128	$1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lstore_x1

	vmovsd	(%r9,%r11,8), %xmm0

	# Add A[i][j] * y_1[j] to the row dot product.
	vmulsd	(%rcx,%r11,8), %xmm0, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	# x2[j] += A[i][j] * y_2[i].
	vmulsd	%xmm3, %xmm0, %xmm0
	vaddsd	(%rdx,%r11,8), %xmm0, %xmm1
	vmovsd	%xmm1, (%rdx,%r11,8)

	incq	%r11
	jmp	.Lscalar_loop

.Lstore_x1:
	# x1[i] += dot(A[i,:], y_1).
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	# Advance A by one row (8*n bytes).
	leaq	(%r9,%rdi,8), %r9
	incq	%r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
