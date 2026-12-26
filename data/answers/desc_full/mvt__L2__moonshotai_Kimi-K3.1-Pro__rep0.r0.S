	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rdi = n, rsi = x1, rdx = x2
	# rcx = y_1, r8 = y_2, r9 = current row of A

	xorl	%r10d, %r10d		# i = 0
	movq	%rdi, %r11
	andq	$-4, %r11		# vectorized column limit: n & ~3

.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	# four-lane dot-product accumulator
	vbroadcastsd	(%r8,%r10,8), %ymm4	# y_2[i] in every lane
	xorl	%eax, %eax		# j = 0

.Lvector_loop:
	cmpq	%r11, %rax
	jge	.Lreduce_dot

	# Accumulate A[i,j..j+3] * y_1[j..j+3].
	vmovupd	(%r9,%rax,8), %ymm1
	vmovupd	(%rcx,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# x2[j..j+3] += A[i,j..j+3] * y_2[i].
	vmovupd	(%rdx,%rax,8), %ymm2
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rax,8)

	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce_dot:
	# Reduce the four double-precision lanes to xmm0[0].
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_loop:
	cmpq	%rdi, %rax
	jge	.Lfinish_row

	vmovsd	(%r9,%rax,8), %xmm1	# A[i,j]

	# Add this column's contribution to the dot product.
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# x2[j] += A[i,j] * y_2[i].
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	(%rdx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)

	incq	%rax
	jmp	.Lscalar_loop

.Lfinish_row:
	# x1[i] += dot(A row i, y_1).
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	incq	%r10
	leaq	(%r9,%rdi,8), %r9	# advance A by one row (n doubles)
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
