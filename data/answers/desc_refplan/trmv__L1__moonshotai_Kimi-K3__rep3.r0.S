	.text
	.globl	trmv
	.type	trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L (advanced to current row), rdx = x, rcx = y
# r8 = i, r9 = j, r10 = i+1, r11 = (i+1) & -4
# ymm0 = vector accumulator, ymm1/xmm1 = temporary
trmv:
	xorl	%r8d, %r8d		# i = 0
.Lrow:
	leaq	1(%r8), %r10		# r10 = i + 1 (entries used in this row)
	movq	%r10, %r11
	andq	$-4, %r11		# r11 = largest multiple of 4 <= i+1
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	xorl	%r9d, %r9d		# j = 0
	cmpq	%r11, %r9
	jae	.Lreduce		# fewer than 4 columns: skip vector part
.Lvec:
	vmovupd	(%rsi,%r9,8), %ymm1	# L[i][j..j+3]
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	cmpq	%r11, %r9
	jb	.Lvec
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# fold 4 lanes into a scalar
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	cmpq	%r10, %r9
	jae	.Lstore			# no remaining columns
.Lscalar:
	vmovsd	(%rsi,%r9,8), %xmm1	# L[i][j]
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	cmpq	%r10, %r9
	jb	.Lscalar
.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)	# y[i] = sum
	leaq	(%rsi,%rdi,8), %rsi	# advance L by one row (8*n bytes)
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Lrow
	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
