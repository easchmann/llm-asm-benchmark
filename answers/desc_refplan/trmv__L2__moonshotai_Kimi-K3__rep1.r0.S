	.text
	.globl	trmv
	.type	trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L (row pointer), rdx = x, rcx = y
#   r8 = i, r9 = j, r10 = i+1, r11 = (i+1) & -4
#   ymm0 = accumulator, ymm1/xmm1 = temporary
trmv:
	xorl	%r8d, %r8d			# i = 0
.Lrow_loop:
	cmpq	%rdi, %r8
	jae	.Ldone				# while (i < n)
	leaq	1(%r8), %r10			# r10 = i + 1 (used entries in row)
	movq	%r10, %r11
	andq	$-4, %r11			# r11 = largest multiple of 4 <= i+1
	vxorpd	%ymm0, %ymm0, %ymm0		# acc = 0
	xorl	%r9d, %r9d			# j = 0
.Lvec_loop:
	cmpq	%r11, %r9
	jae	.Lvec_done			# while (j < r11)
	vmovupd	(%rdx,%r9,8), %ymm1		# x[j..j+3]
	vmulpd	(%rsi,%r9,8), %ymm1, %ymm1	# L[i][j..j+3] * x[j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	jmp	.Lvec_loop
.Lvec_done:
	# horizontal sum of ymm0 into xmm0 (low scalar)
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		# fold high lane into low
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1.low = xmm0.high
	vaddsd	%xmm1, %xmm0, %xmm0		# scalar sum in xmm0.low
.Lscalar_loop:
	cmpq	%r10, %r9
	jae	.Lrow_done			# while (j <= i)
	vmovsd	(%rdx,%r9,8), %xmm1		# x[j]
	vmulsd	(%rsi,%r9,8), %xmm1, %xmm1	# L[i][j] * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	jmp	.Lscalar_loop
.Lrow_done:
	vmovsd	%xmm0, (%rcx,%r8,8)		# y[i] = sum
	leaq	(%rsi,%rdi,8), %rsi		# advance L to next row
	incq	%r8
	jmp	.Lrow_loop
.Ldone:
	vzeroupper
	ret
	.size	trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
