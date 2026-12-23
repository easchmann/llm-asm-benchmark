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
	#   rdi = n
	#   rsi = L (pointer to current row of L, advanced by 8*n per row)
	#   rdx = x (base pointer; used with scaled index addressing)
	#   rcx = y (output pointer, advanced by 8 per row)
	#
	# Working registers (all caller-saved, nothing needs saving):
	#   r8  = row index i
	#   r9  = column index j
	#   r10 = i + 1  (number of valid entries in the row)
	#   r11 = (i + 1) & ~3  (vector-loop bound, multiple of 4, <= i+1)
	#   ymm0 = 4-lane partial sums for the row
	#   ymm1, ymm2, ymm3 = temporaries

	xor	r8, r8
.Louter:
	# r10 = i + 1, r11 = (i+1) & ~3
	lea	r10, [r8 + 1]
	mov	r11, r10
	and	r11, -4

	vxorps	ymm0, ymm0, ymm0	# clear accumulator
	xor	r9, r9			# j = 0
	test	r11, r11
	je	.Lreduce		# no full 4-wide chunk in this row

.Lvec:
	vmovupd	ymm1, [rsi + r9*8]	# L[i][j..j+3]
	vmulpd	ymm2, ymm1, [rdx + r9*8]  # * x[j..j+3]
	vaddpd	ymm0, ymm0, ymm2	  # accumulate
	add	r9, 4
	cmp	r9, r11
	jb	.Lvec

.Lreduce:
	# Horizontal reduction of the four lanes of ymm0 into xmm0[63:0]
	vextractf128 xmm2, ymm0, 1
	vaddpd	xmm2, xmm0, xmm2	# lane0+lane2, lane1+lane3
	vpermilpd xmm3, xmm2, 1		# swap lanes
	vaddsd	xmm0, xmm2, xmm3	# complete reduction in low double

	# Scalar tail: j from r11 up to and including i (i.e. while j < i+1)
	cmp	r9, r10
	jae	.Lstore
.Lsc:
	vmovsd	xmm1, [rsi + r9*8]	# L[i][j]
	vmulsd	xmm1, xmm1, [rdx + r9*8]  # * x[j]
	vaddsd	xmm0, xmm0, xmm1	  # accumulate
	inc	r9
	cmp	r9, r10
	jb	.Lsc

.Lstore:
	vmovsd	[rcx], xmm0		# y[i] = sum
	add	rcx, 8			# next y element
	lea	rsi, [rsi + rdi*8]	# advance row pointer by 8*n bytes
	inc	r8
	cmp	r8, rdi
	jb	.Louter

	vzeroupper
	ret
	.size trmv, .-trmv
