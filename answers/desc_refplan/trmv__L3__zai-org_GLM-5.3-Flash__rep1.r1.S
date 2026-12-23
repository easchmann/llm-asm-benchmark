# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y = L * x, where L is an n x n lower triangular matrix
# (row-major, element (i,j) at L[i*n + j], only j <= i is valid).
# Only columns 0..i of each row are ever read, so the arbitrary
# values above the diagonal are never touched.
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (256-bit) with separate mul/add; no AVX-512, no calls.

	.text
	.globl trmv
	.type trmv, @function
trmv:
	# System V entry state:
	#   %rdi = n
	#   %rsi = L (pointer to current row of L, advanced by 8*n per row)
	#   %rdx = x (base pointer; used with scaled index addressing)
	#   %rcx = y (output pointer, advanced by 8 per row)
	#
	# Working registers (all caller-saved, nothing needs saving):
	#   %r8  = row index i
	#   %r9  = column index j
	#   %r10 = i + 1  (number of valid entries in the row)
	#   %r11 = (i + 1) & ~3  (vector-loop bound, multiple of 4, <= i+1)
	#   %ymm0 = 4-lane partial sums for the row
	#   %ymm1, %ymm2, %ymm3 / %xmm1..%xmm3 = temporaries

	xor	%r8, %r8
.Louter:
	# r10 = i + 1, r11 = (i+1) & ~3
	lea	1(%r8), %r10
	mov	%r10, %r11
	and	$-4, %r11

	vxorps	%ymm0, %ymm0, %ymm0	# clear accumulator
	xor	%r9, %r9		# j = 0
	test	%r11, %r11
	je	.Lreduce		# no full 4-wide chunk in this row

.Lvec:
	vmovupd	(%rsi,%r9,8), %ymm1		# L[i][j..j+3]
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm2	# * x[j..j+3]
	vaddpd	%ymm2, %ymm0, %ymm0		# accumulate
	add	$4, %r9
	cmp	%r11, %r9
	jb	.Lvec

.Lreduce:
	# Horizontal reduction of the four lanes of ymm0 into xmm0[63:0]
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm2	# lane0+lane2, lane1+lane3
	vpermilpd	$1, %xmm2, %xmm3	# swap the two doubles
	vaddsd	%xmm3, %xmm2, %xmm0	# complete reduction in low double

	# Scalar tail: j from r9 (== r11) up to and including i
	cmp	%r10, %r9
	jae	.Lstore
.Lsc:
	vmovsd	(%rsi,%r9,8), %xmm1		# L[i][j]
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1	# * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0		# accumulate
	inc	%r9
	cmp	%r10, %r9
	jb	.Lsc

.Lstore:
	vmovsd	%xmm0, (%rcx)		# y[i] = sum
	add	$8, %rcx		# next y element
	lea	(%rsi,%rdi,8), %rsi	# advance row pointer by 8*n bytes
	inc	%r8
	cmp	%rdi, %r8
	jb	.Louter

	vzeroupper
	ret
	.size trmv, .-trmv
