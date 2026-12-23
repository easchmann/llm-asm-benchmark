# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# System V:  m = rdi, n = rsi, alpha = xmm0, A = rdx, B = rcx
#
# Row-major, A is m x m unit lower triangular (only entries A[k][i] with
# k > i are read; the diagonal is implicitly 1), B is m x n, updated in
# place:
#   B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
# Rows are processed in increasing i, so the in-place update only reads
# rows k > i, which have not been overwritten yet.

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rsi, %r12
	andq	$-4, %r12		# r12 = n & ~3 (vector/scalar split)

	leaq	(,%rdi,8), %r13		# r13 = 8*m   (A row stride in bytes)
	leaq	(,%rsi,8), %r14		# r14 = 8*n   (B row stride in bytes)

	vbroadcastsd %xmm0, %ymm0	# ymm0 = alpha in all 4 lanes
					# (xmm0 low lane still holds alpha)

	xorl	%r9d, %r9d		# r9  = i = 0
	movq	%rcx, %r8		# r8  -> B row i

.Lrow:
	# ---- accumulate: B[i][:] += A[k][i] * B[k][:] for k = i+1 .. m-1 ----
	leaq	1(%r9), %r11		# r11 = k = i+1
	leaq	(%r8,%r14), %r10	# r10 -> B row k = B row i+1

	# rax -> A[k][i] = A + 8*((i+1)*m + i)
	movq	%r9, %rax
	imulq	%rdi, %rax		# rax = i*m
	leaq	(%rdx,%rax,8), %rax	# A + 8*i*m
	addq	%r13, %rax		# + 8*m
	leaq	(%rax,%r9,8), %rax	# + 8*i

	cmpq	%rdi, %r11
	jae	.Lscale			# i == m-1: nothing to accumulate

.Lk:
	vbroadcastsd (%rax), %ymm2	# ymm2 = A[k][i] in all 4 lanes

	xorl	%ebx, %ebx		# rbx = j = 0
.Lkvec:					# vector part: j < r12, 4 wide
	cmpq	%r12, %rbx
	jae	.Lktail
	vmovupd	(%r8,%rbx,8), %ymm3	# B[i][j..j+3]
	vmovupd	(%r10,%rbx,8), %ymm4	# B[k][j..j+3]
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lkvec
.Lktail:				# scalar part: j < n
	cmpq	%rsi, %rbx
	jae	.Lknext
	movsd	(%r10,%rbx,8), %xmm3	# B[k][j]
	mulsd	%xmm2, %xmm3		#       * A[k][i]
	addsd	(%r8,%rbx,8), %xmm3	#       + B[i][j]
	movsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lktail
.Lknext:
	addq	%r13, %rax		# A[(k+1)][i]
	addq	%r14, %r10		# B row k+1
	incq	%r11
	cmpq	%rdi, %r11
	jb	.Lk

	# ---- scale: B[i][:] *= alpha ----
.Lscale:
	xorl	%ebx, %ebx		# j = 0
.Lsvec:
	cmpq	%r12, %rbx
	jae	.Lstail
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lsvec
.Lstail:
	cmpq	%rsi, %rbx
	jae	.Lrownext
	movsd	(%r8,%rbx,8), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lstail
.Lrownext:
	addq	%r14, %r8		# B row i+1
	incq	%r9
	cmpq	%rdi, %r9
	jb	.Lrow

	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
