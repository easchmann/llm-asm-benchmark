	.text
	.globl	trmv
	.type	trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L (advanced to point at the current row),
#   rdx = x, rcx = y
#   r8 = i (row index), r9 = j (column index)
#   r10 = i + 1 (entries used in row i), r11 = r10 & -4 (vector bound)
#   ymm0 = 4-lane accumulator, ymm1 / xmm1 = temporaries

trmv:
	xorl	%r8d, %r8d		# i = 0

row_loop:
	leaq	1(%r8), %r10		# r10 = i + 1
	movq	%r10, %r11
	andq	$-4, %r11		# r11 = (i + 1) & -4

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	xorl	%r9d, %r9d		# j = 0

	# Vector part: process 4 columns at a time, j < r11.
	# Since r11 <= i + 1, only columns j+3 <= i are ever read.
	cmpq	%r11, %r9
	jae	vec_done
vec_loop:
	vmovupd	(%rsi,%r9,8), %ymm1	# L[i][j..j+3]
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1	# * x[j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	cmpq	%r11, %r9
	jb	vec_loop
vec_done:

	# Horizontal reduction: sum the 4 lanes of ymm0 into xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# lanes 0+2, 1+3
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# full sum in low double

	# Scalar part: remaining columns j = r11 .. i.
	cmpq	%r10, %r9
	jae	scalar_done
scalar_loop:
	vmovsd	(%rsi,%r9,8), %xmm1	# L[i][j]
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1	# * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	cmpq	%r10, %r9
	jb	scalar_loop
scalar_done:

	vmovsd	%xmm0, (%rcx,%r8,8)	# y[i] = sum
	leaq	(%rsi,%rdi,8), %rsi	# advance to next row of L (+= n*8)
	incq	%r8
	cmpq	%rdi, %r8
	jb	row_loop

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
