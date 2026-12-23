# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# System V calling convention:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# C is n x n, A is n x m, both row-major (8-byte doubles).
# Only elements C[i*n+j] with j <= i are read or written.
#
# Uses AVX/AVX2 (four doubles per vector).  The four values
# A[(j+d)*m+k] (d = 0..3) for one step of k are brought together
# with vmovsd/vmovhpd/vinsertf128 (no gather instruction, no FMA,
# no AVX-512).  Leaf function, calls nothing.

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# ymm0 = alpha x4 (xmm0 keeps scalar alpha)
	# ymm1 = beta  x4 (xmm1 keeps scalar beta)
	vbroadcastsd	%xmm0, %ymm0
	vbroadcastsd	%xmm1, %ymm1

	# Row-address offsets for A, in bytes:
	#   r15 = 8*m   (row j+1 vs row j)
	#   r12 = 16*m  (row j+2 vs row j)
	#   r13 = 24*m  (row j+3 vs row j)
	movq	%rsi, %r15
	shlq	$3, %r15
	leaq	(%r15,%r15), %r12
	leaq	(%r15,%r12), %r13

	xorl	%ebx, %ebx		# i = 0
.Lrow_loop:
	# r14 = A + 8*i*m   (start of A row i)
	movq	%rbx, %rax
	imulq	%rsi, %rax
	leaq	(%rcx,%rax,8), %r14
	# r8  = C + 8*i*n   (start of C row i)
	movq	%rbx, %rax
	imulq	%rdi, %rax
	leaq	(%rdx,%rax,8), %r8

	# r9 = (i+1) >> 2 = number of complete 4-column blocks (j+3 <= i)
	leaq	1(%rbx), %rax
	shrq	$2, %rax
	movq	%rax, %r9
	xorl	%ebp, %ebp		# j = 0
	testq	%r9, %r9
	je	.Ltail_check

	# ---- full 4-column blocks: columns j..j+3, all <= i ----
.Lvec_block:
	vmovdqu	(%r8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2	# acc = beta * C[i, j..j+3]
	movq	%r14, %r10		# r10 -> A[i, k]
	movq	%rbp, %rax
	imulq	%rsi, %rax
	leaq	(%rcx,%rax,8), %r11	# r11 -> A[j, k]
	movq	%rsi, %rax		# k counter = m
.Lk_vec:
	vmovsd	(%r10), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * A[i,k]
	vbroadcastsd	%xmm4, %ymm4
	vmovsd	(%r11), %xmm3		# A[(j+0)*m+k] -> lane 0
	vmovhpd	(%r11,%r15), %xmm3, %xmm3 # A[(j+1)*m+k] -> lane 1
	vmovsd	(%r11,%r12), %xmm5	# A[(j+2)*m+k] -> lane 2
	vmovhpd	(%r11,%r13), %xmm5, %xmm5 # A[(j+3)*m+k] -> lane 3
	vinsertf128	$1, %xmm5, %ymm3, %ymm3
	vmulpd	%ymm3, %ymm4, %ymm5	# (alpha*A[i,k]) * A[j+d,k]
	vaddpd	%ymm5, %ymm2, %ymm2
	addq	$8, %r10
	addq	$8, %r11
	decq	%rax			# exactly m iterations
	jne	.Lk_vec
	vmovdqu	%ymm2, (%r8)		# store C[i, j..j+3]
	addq	$32, %r8
	addq	$4, %rbp
	decq	%r9
	jne	.Lvec_block

	# ---- scalar tail: remaining 0..3 columns, all with j <= i ----
.Ltail_check:
	cmpq	%rbx, %rbp
	ja	.Lrow_end		# nothing left if j > i
	movq	%rbp, %rax
	imulq	%rsi, %rax
	leaq	(%rcx,%rax,8), %r9	# r9 = A + 8*j*m (row j of A)
.Ltail_loop:
	movq	%r14, %r10		# r10 -> A[i, k]
	movq	%r9, %r11		# r11 -> A[j, k]
	movq	%rsi, %rax		# k counter = m
	vmovsd	(%r8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2	# acc = beta * C[i,j]
.Lk_scalar:
	vmovsd	(%r10), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * A[i,k]
	vmulsd	(%r11), %xmm4, %xmm4	# * A[j,k]
	vaddsd	%xmm4, %xmm2, %xmm2
	addq	$8, %r10
	addq	$8, %r11
	decq	%rax			# exactly m iterations
	jne	.Lk_scalar
	vmovsd	%xmm2, (%r8)		# store C[i,j]
	addq	$8, %r8
	incq	%rbp
	addq	%r15, %r9		# next row of A
	cmpq	%rbx, %rbp
	jbe	.Ltail_loop		# while j <= i

.Lrow_end:
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lrow_loop		# while i < n

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
