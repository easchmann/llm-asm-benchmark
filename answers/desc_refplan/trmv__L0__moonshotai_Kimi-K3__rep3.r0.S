	.text
	.globl	trmv
	.type	trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L (advanced one row per iteration), rdx = x, rcx = y
# r8 = i, r9 = j, r10 = i+1, r11 = (i+1) & -4
# ymm0 = 4-lane accumulator, ymm1 = temporary
trmv:
	xorl	%r8d, %r8d		# i = 0
.Lrow:
	leaq	1(%r8), %r10		# r10 = i + 1 (used entries in this row)
	movq	%r10, %r11
	andq	$-4, %r11		# r11 = vector-part length (multiple of 4)

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	xorl	%r9d, %r9d		# j = 0
	cmpq	%r11, %r9
	jge	.Lreduce		# skip vector part if fewer than 4 entries

.Lvec:					# for j = 0; j < r11; j += 4
	vmovupd	(%rsi,%r9,8), %ymm1	# L[i][j..j+3]
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1	# * x[j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	cmpq	%r11, %r9
	jl	.Lvec

.Lreduce:				# horizontal sum of ymm0 into xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%r8, %r9		# here r9 == r11; scalar part: j <= i
	jg	.Lstore
.Lscal:
	vmovsd	(%rsi,%r9,8), %xmm1	# L[i][j]
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1	# * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	cmpq	%r8, %r9
	jle	.Lscal

.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)	# y[i] = sum
	leaq	(%rsi,%rdi,8), %rsi	# advance to next row of L (8*n bytes)
	incq	%r8
	cmpq	%rdi, %r8
	jl	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
