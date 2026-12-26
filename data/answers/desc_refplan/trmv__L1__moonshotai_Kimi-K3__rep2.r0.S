	.text
	.globl	trmv
	.type	trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L (row pointer, advances by 8*n per row),
#   rdx = x, rcx = y
#   r8 = i, r9 = j, r10 = i+1, r11 = (i+1) & -4
#   ymm0 = accumulator, ymm1/xmm1 = temporary

trmv:
	testq	%rdi, %rdi
	jle	.Ldone			# nothing to do if n <= 0
	xorl	%r8d, %r8d		# i = 0

.Lrow:
	leaq	1(%r8), %r10		# r10 = i + 1 = used entries in row i
	movq	%r10, %r11
	andq	$-4, %r11		# r11 = largest multiple of 4 <= i+1
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	xorl	%r9d, %r9d		# j = 0

	# vector part: 4 columns at a time, only columns 0 .. r11-1
.Lvec:
	cmpq	%r11, %r9
	jge	.Lvecdone
	vmovupd	(%rsi,%r9,8), %ymm1	# L[i][j..j+3]
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	jmp	.Lvec
.Lvecdone:

	# horizontal sum of ymm0 -> low lane of xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# scalar part: remaining columns j = r11 .. i
.Lscalar:
	cmpq	%r10, %r9
	jge	.Lscalardone
	vmovsd	(%rsi,%r9,8), %xmm1	# L[i][j]
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	jmp	.Lscalar
.Lscalardone:

	vmovsd	%xmm0, (%rcx,%r8,8)	# y[i] = sum
	leaq	(%rsi,%rdi,8), %rsi	# advance to next row of L
	incq	%r8
	cmpq	%rdi, %r8
	jl	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
