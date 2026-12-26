# void trmv(long n, const double *L, const double *x, double *y)
#
#   y = L * x ,  L is n x n lower triangular, stored row-major (element (i,j)
#   at L[i*n+j]); only entries with j <= i are meaningful.  x, y have n
#   elements.  No arrays overlap, n >= 1, y is write-only.
#
# System V AM64:  rdi = n, rsi = L, rdx = x, rcx = y
#
# Strategy: for every row i we build the dot product of row i with x.
#   - columns 0 .. ((i+1) & -4) - 1 are processed 4 at a time with AVX
#     (4.accumulate in the four lanes of ymm0), which never touches an
#     entry above the diagonal because the vector part stops at a multiple
#     of 4 that is <= i+1.
#   - the remaining columns (the tail) are done with scalar SSE2/AVX code.
# The four lane sums are reduced to one scalar, the tail is added to it and
# the result stored in y[i].
# Only caller-saved registers are used, so nothing has to be saved/restored.

	.file	"trmv.S"
	.text
	.globl	trmv
	.type	trmv, @function

trmv:
	testq	%rdi, %rdi		# n <= 0 -> nothing to do
	jle	.Lexit

	xorl	%r8d, %r8d		# i = 0

.Lrow:
	leaq	1(%r8), %r10		# r10 = i+1 = #used entries of this row
	movq	%r10, %r11
	andq	$-4, %r11		# r11 = (i+1) & -4 : end of vector part
	vxorpd	%ymm0, %ymm0, %ymm0	# clear the 4-lane accumulator
	xorl	%r9d, %r9d		# j = 0

	cmpq	%r11, %r9
	jae	.Lreduce		# no full vector block in this row

	# --- vector part: j = 0,4,8,... < r11 -----------------------------
	.p2align 4
.Lvec:
	vmovupd	(%rsi,%r9,8), %ymm1	# L[i][j..j+3]  (row pointer, stride 1)
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1	# * x[j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate in 4 lanes
	addq	$4, %r9
	cmpq	%r11, %r9
	jb	.Lvec

	# --- horizontal reduction of ymm0 to one scalar -------------------
.Lreduce:
	vhaddpd	%ymm0, %ymm0, %ymm0	# [a0+a1, a0+a1, a2+a3, a2+a3]
	vextractf128	$1, %ymm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# = (a0+a1) + (a2+a3)

	# --- scalar tail: j = r11 .. i ------------------------------------
	cmpq	%r10, %r9
	jae	.Lstore

	.p2align 4
.Ltail:
	vmovsd	(%rsi,%r9,8), %xmm1	# L[i][j]   (j <= i, so j is valid)
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	cmpq	%r10, %r9
	jb	.Ltail

	# --- store result and advance to the next row ---------------------
.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)	# y[i] = sum
	leaq	(%rsi,%rdi,8), %rsi	# next row: stride n elements (row-major)
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Lrow

.Lexit:
	vzeroupper			# avoid AVX/SSE transition penalties
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
