	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	# rdi = n, rsi = L (pointer to current row), rdx = x, rcx = y
	xorq	%r8, %r8			# i = 0

.Lrow:
	leaq	1(%r8), %r10			# r10 = i + 1  (entries used in row)
	movq	%r10, %r11
	andq	$-4, %r11			# r11 = (i+1) & -4  (vectorized part)

	vxorpd	%ymm0, %ymm0, %ymm0		# acc = 0.0
	xorq	%r9, %r9			# j = 0

	cmpq	%r11, %r9
	jae	.Lreduce			# nothing to vectorize

.Lvec:
	vmovupd	(%rsi,%r9,8), %ymm1		# L[i][j..j+3]
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1	# * x[j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	cmpq	%r11, %r9
	jb	.Lvec

.Lreduce:
	# ymm0 = [a0, a1, a2, a3]  ->  scalar sum
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = [a2, a3]
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [a0+a2, a1+a3]
	vmovhlps %xmm0, %xmm0, %xmm1		# xmm1 low = a1+a3
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 low = total

.Lscalar:
	# j == r11 here; scalar tail for columns j = r11 .. i
	cmpq	%r10, %r9
	jae	.Lstore
	vmovsd	(%rsi,%r9,8), %xmm1
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	jmp	.Lscalar

.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)		# y[i] = sum
	leaq	(%rsi,%rdi,8), %rsi		# next row: + 8*n bytes
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
