	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	# ------------------------------------------------------------------
	# void trmm(long m, long n, double alpha, const double *A, double *B)
	#
	# System V AMD64 arguments:
	#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
	#
	# Only caller-saved registers are used (rdi, rsi, rdx, rcx, rax,
	# r8..r11 and the vector registers), so there is no prologue, no
	# stack frame and no callee-saved register to preserve.  The
	# function is a leaf and makes no calls.
	#
	# Loop re-ordering (bit-identical result, see the derivation):
	#   for i = 0..m-1
	#     for k = i+1..m-1            # axpy: row_i += A[k,i] * row_k
	#       for j = 0..n-1            # unit stride in B (row major)
	#     for j = 0..n-1              # scale row_i by alpha
	# Only k > i is ever read from A (unit lower triangular, implicit 1
	# on the diagonal), and rows k > i of B are read before they are
	# written, exactly as in the reference code.
	#
	# NOTE (plan fix): the scalar remainder must cover the LAST n & 3
	# columns of a row, i.e. columns n & ~3 .. n-1.  The descending
	# counter therefore runs t = n, n-1, ... and stops as soon as t is a
	# multiple of 4 (t == n & ~3, tested with `testq $3, t`).
	# ------------------------------------------------------------------

	vbroadcastsd	%xmm0, %ymm0		# ymm0 = alpha in all 4 lanes

	# r8 = &A[m*m] = A + 8*m*m  (exclusive end of every k walk)
	movq	%rdi, %rax
	imulq	%rdi, %rax			# rax = m*m
	leaq	(%rdx,%rax,8), %r8
	# rdx = &A[(0+1)*m + 0] = A + 8*m  (k walk start for i = 0)
	leaq	(%rdx,%rdi,8), %rdx

	# r9 = B + 8*m*n (one-past-the-end of B), r10 = &B[0,0]
	movq	%rdi, %rax
	imulq	%rsi, %rax			# rax = m*n
	leaq	(%rcx,%rax,8), %r9
	movq	%rcx, %r10

.Louter:					# for i = 0 .. m-1
	cmpq	%r9, %r10
	jae	.Ldone

	leaq	(%r10,%rsi,8), %r11		# r11 = &B[i+1,0]
	movq	%rdx, %rax			# rax = &A[k,i], k = i+1

.Lkloop:					# for k = i+1 .. m-1
	cmpq	%r8, %rax
	jae	.Lkdone

	vbroadcastsd	(%rax), %ymm3		# ymm3 = A[k,i] in 4 lanes

	# ---- vector part: columns 0 .. (n&~3)-1, 4 doubles per step ------
	movq	%rsi, %rcx
	andq	$-4, %rcx			# rcx = n & ~3
.Lvloop:
	testq	%rcx, %rcx
	jz	.Lvdone
	vmovupd	-32(%r10,%rcx,8), %ymm1		# B[i, c-4..c-1]
	vmulpd	-32(%r11,%rcx,8), %ymm3, %ymm2	# A[k,i] * B[k, c-4..c-1]
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, -32(%r10,%rcx,8)
	subq	$4, %rcx
	jmp	.Lvloop
.Lvdone:

	# ---- scalar tail: columns (n&~3) .. n-1, one double per step -----
	movq	%rsi, %rcx			# rcx = n
.Lsloop:
	testq	$3, %rcx			# stop exactly at rcx = n & ~3
	jz	.Lsdone
	vmovsd	-8(%r10,%rcx,8), %xmm1		# B[i, rcx-1]
	vmovsd	-8(%r11,%rcx,8), %xmm2		# B[k, rcx-1]
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, -8(%r10,%rcx,8)
	decq	%rcx
	jmp	.Lsloop
.Lsdone:

	leaq	(%rax,%rdi,8), %rax		# k++: A column step = 8*m
	leaq	(%r11,%rsi,8), %r11		# row k++:  B row step = 8*n
	jmp	.Lkloop
.Lkdone:

	# ---- multiply row i by alpha ------------------------------------
	movq	%rsi, %rcx
	andq	$-4, %rcx			# rcx = n & ~3
.Laloop:
	testq	%rcx, %rcx
	jz	.Ladone
	vmovupd	-32(%r10,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, -32(%r10,%rcx,8)
	subq	$4, %rcx
	jmp	.Laloop
.Ladone:
	movq	%rsi, %rcx			# rcx = n
.Lasloop:
	testq	$3, %rcx			# stop exactly at rcx = n & ~3
	jz	.Lasdone
	vmovsd	-8(%r10,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, -8(%r10,%rcx,8)
	decq	%rcx
	jmp	.Lasloop
.Lasdone:

	# ---- advance to the next i --------------------------------------
	leaq	(%r10,%rsi,8), %r10		# next row of B:      + 8*n
	leaq	8(%rdx,%rdi,8), %rdx		# k walk start:       + 8*m + 8
	addq	$8, %r8				# k walk exclusive end: + 8
	jmp	.Louter

.Ldone:
	vzeroupper
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
