# trmm(long m, long n, double alpha, const double *A, double *B)
#
#   rdi = m      (rows of A and B)
#   rsi = n      (columns of B)
#   xmm0 = alpha
#   rdx = A      (m x m, row-major, unit lower triangular)
#   rcx = B      (m x n, row-major, in / out)
#
#   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
#
# Rows of B are visited in increasing i, and rows k > i are still
# untouched at that moment, so the in-place update is well defined.
#
# Vectorisation: 32 columns (8 AVX vectors) of a row are kept in
# eight YMM accumulators while the loop over k travels down the
# column A[*][i], so every element is loaded exactly once per (i,k).
# 32-wide chunks first, then 8-wide, then 4-wide, then scalar.

	.text
	.globl	trmm
	.type	trmm, @function

trmm:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Lreturn
	testq	%rsi, %rsi
	jle	.Lreturn

	vbroadcastsd	%xmm0, %ymm15		# ymm15 = alpha in all lanes

	movq	%rsi, %r8
	shlq	$3, %r8				# r8 = 8*n : row stride of B (bytes)
	movq	%rdi, %r9
	shlq	$3, %r9				# r9 = 8*m : row stride of A (bytes)

	movq	%rcx, %r12			# r12 = &B[i][0]
	leaq	(%rdx,%r9), %r13		# r13 = &A[i+1][i]   (i = 0 -> &A[1][0])
	leaq	-1(%rdi), %r14			# r14 = m-i-1 (number of k rows)

# ---- row loop: i = 0 .. m-1 --------------------------------------------
.Lrow:
	movq	%rsi, %rdx			# rdx = columns left in this row
	movq	%r12, %r10			# r10 = &B[i][j]

	# ---------- 32 columns per chunk ---------------------------------
	cmpq	$32, %rdx
	jb	.Llt32

	.p2align 4
.Lj32:
	vmovupd	0(%r10), %ymm0
	vmovupd	32(%r10), %ymm1
	vmovupd	64(%r10), %ymm2
	vmovupd	96(%r10), %ymm3
	vmovupd	128(%r10), %ymm4
	vmovupd	160(%r10), %ymm5
	vmovupd	192(%r10), %ymm6
	vmovupd	224(%r10), %ymm7

	leaq	(%r10,%r8), %rcx		# rcx = &B[k][j], k = i+1
	movq	%r13, %rax			# rax = &A[k][i], k = i+1
	movq	%r14, %r11			# r11 = remaining k rows
	testq	%r11, %r11
	je	.Lk32end

	.p2align 4
.Lk32:
	vbroadcastsd	(%rax), %ymm8		# c = A[k][i]
	vmulpd	0(%rcx), %ymm8, %ymm9		# c * B[k][j+j0]
	vaddpd	%ymm9, %ymm0, %ymm0
	vmulpd	32(%rcx), %ymm8, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vmulpd	64(%rcx), %ymm8, %ymm9
	vaddpd	%ymm9, %ymm2, %ymm2
	vmulpd	96(%rcx), %ymm8, %ymm9
	vaddpd	%ymm9, %ymm3, %ymm3
	vmulpd	128(%rcx), %ymm8, %ymm9
	vaddpd	%ymm9, %ymm4, %ymm4
	vmulpd	160(%rcx), %ymm8, %ymm9
	vaddpd	%ymm9, %ymm5, %ymm5
	vmulpd	192(%rcx), %ymm8, %ymm9
	vaddpd	%ymm9, %ymm6, %ymm6
	vmulpd	224(%rcx), %ymm8, %ymm9
	vaddpd	%ymm9, %ymm7, %ymm7

	addq	%r9, %rax			# next row of A in this column
	addq	%r8, %rcx			# next row of B
	decq	%r11
	jne	.Lk32

.Lk32end:
	vmulpd	%ymm15, %ymm0, %ymm0		# multiply by alpha
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3
	vmulpd	%ymm15, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm5, %ymm5
	vmulpd	%ymm15, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm7, %ymm7

	vmovupd	%ymm0, 0(%r10)
	vmovupd	%ymm1, 32(%r10)
	vmovupd	%ymm2, 64(%r10)
	vmovupd	%ymm3, 96(%r10)
	vmovupd	%ymm4, 128(%r10)
	vmovupd	%ymm5, 160(%r10)
	vmovupd	%ymm6, 192(%r10)
	vmovupd	%ymm7, 224(%r10)

	addq	$256, %r10
	subq	$32, %rdx
	cmpq	$32, %rdx
	jae	.Lj32

	# ---------- 8 columns per chunk ----------------------------------
.Llt32:
	cmpq	$8, %rdx
	jb	.Llt8

	.p2align 4
.Lj8:
	vmovupd	0(%r10), %ymm0
	vmovupd	32(%r10), %ymm1

	leaq	(%r10,%r8), %rcx
	movq	%r13, %rax
	movq	%r14, %r11
	testq	%r11, %r11
	je	.Lk8end

	.p2align 4
.Lk8:
	vbroadcastsd	(%rax), %ymm2
	vmulpd	0(%rcx), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmulpd	32(%rcx), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	%r9, %rax
	addq	%r8, %rcx
	decq	%r11
	jne	.Lk8

.Lk8end:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm0, 0(%r10)
	vmovupd	%ymm1, 32(%r10)

	addq	$64, %r10
	subq	$8, %rdx
	cmpq	$8, %rdx
	jae	.Lj8

	# ---------- 4 columns per chunk ----------------------------------
.Llt8:
	cmpq	$4, %rdx
	jb	.Lscalar

	.p2align 4
.Lj4:
	vmovupd	0(%r10), %ymm0

	leaq	(%r10,%r8), %rcx
	movq	%r13, %rax
	movq	%r14, %r11
	testq	%r11, %r11
	je	.Lk4end

	.p2align 4
.Lk4:
	vbroadcastsd	(%rax), %ymm1
	vmulpd	0(%rcx), %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%r9, %rax
	addq	%r8, %rcx
	decq	%r11
	jne	.Lk4

.Lk4end:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, 0(%r10)

	addq	$32, %r10
	subq	$4, %rdx
	cmpq	$4, %rdx
	jae	.Lj4

	# ---------- up to 3 scalar columns -------------------------------
.Lscalar:
	testq	%rdx, %rdx
	je	.Lnextrow

.Ls:
	vmovsd	0(%r10), %xmm0
	leaq	(%r10,%r8), %rcx
	movq	%r13, %rax
	movq	%r14, %r11
	testq	%r11, %r11
	je	.Lsend

.Lsk:
	vmovsd	0(%rax), %xmm1
	vmulsd	0(%rcx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%r9, %rax
	addq	%r8, %rcx
	decq	%r11
	jne	.Lsk

.Lsend:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%r10)

	addq	$8, %r10
	decq	%rdx
	jne	.Ls

	# ---- advance to next row of B -----------------------------------
.Lnextrow:
	addq	%r8, %r12			# next B row
	addq	%r9, %r13			# A pointer moves down one row...
	addq	$8, %r13			# ...and right one column
	decq	%r14				# one k row less
	decq	%rdi
	jne	.Lrow

.Lreturn:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	trmm, .-trmm
