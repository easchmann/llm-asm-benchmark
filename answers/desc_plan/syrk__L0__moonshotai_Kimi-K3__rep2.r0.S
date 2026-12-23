# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# System V calling convention:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# C is n x n, A is n x m, both row-major (8-byte doubles).
# Only elements C[i*n+j] with j <= i are read or written.
#
# Uses AVX2 (4 doubles per vector, vgatherqpd for the A[j..j+3][k]
# accesses).  No FMA and no AVX-512.  Leaf function, calls nothing.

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
	subq	$40, %rsp		# 32-byte scratch slot (+ pad)

	# ymm0 = alpha x4 (xmm0 keeps scalar alpha)
	# ymm1 = beta  x4 (xmm1 keeps scalar beta)
	vbroadcastsd	%xmm0, %ymm0
	vbroadcastsd	%xmm1, %ymm1

	# r15 = 8*m = row stride of A in bytes
	movq	%rsi, %r15
	shlq	$3, %r15

	# ymm7 = index template [0, m, 2*m, 3*m] (element indices)
	leaq	(%rsi,%rsi), %rax	# 2*m
	movq	$0, (%rsp)
	movq	%rsi, 8(%rsp)
	movq	%rax, 16(%rsp)
	addq	%rsi, %rax		# 3*m
	movq	%rax, 24(%rsp)
	vmovdqu	(%rsp), %ymm7

	# ymm8 = [4*m, 4*m, 4*m, 4*m] (per-block index increment)
	leaq	(%rax,%rsi), %rax	# 4*m
	vmovq	%rax, %xmm8
	vpbroadcastq	%xmm8, %ymm8

	# ymm9 = permanent all-ones gather mask
	vpcmpeqd	%ymm9, %ymm9, %ymm9

	xorl	%ebx, %ebx		# i = 0
.Lrow_loop:
	# Row pointers for this i:
	#   r12 = C + 8*i*n   (start of C row i)
	#   r13 = A + 8*i*m   (start of A row i)
	movq	%rbx, %rax
	imulq	%rdi, %rax
	leaq	(%rdx,%rax,8), %r12
	movq	%rbx, %rax
	imulq	%rsi, %rax
	leaq	(%rcx,%rax,8), %r13

	# r9 = (i+1) >> 2  = number of complete 4-column blocks (cols j <= i)
	leaq	1(%rbx), %rax
	shrq	$2, %rax
	movq	%rax, %r9
	xorl	%ebp, %ebp		# j = 0
	movq	%r12, %r8		# current C element/block pointer
	vmovdqa	%ymm7, %ymm6		# gather indices = [(j+d)*m], j = 0
	testq	%r9, %r9
	je	.Ltail_check

	# ---- full 4-column blocks: columns j, j+1, j+2, j+3 (all <= i) ----
.Lvec_block:
	vmovdqu	(%r8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2	# acc = beta * C[i, j..j+3]
	movq	%r13, %r10		# r10 -> A[i, k]
	movq	%rcx, %r11		# r11 = A + 8*k
	leaq	(%r13,%r15), %rax	# end of A row i
.Lk_vec:
	vmovsd	(%r10), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * A[i,k]
	vbroadcastsd	%xmm4, %ymm4
	vmovdqa	%ymm9, %ymm10		# fresh mask (gather zeroes it)
	vgatherqpd	(%r11,%ymm6,8), %ymm10, %ymm3	# A[(j+d)*m + k]
	vmulpd	%ymm3, %ymm4, %ymm5	# (alpha*A[i,k]) * A[j+d,k]
	vaddpd	%ymm5, %ymm2, %ymm2
	addq	$8, %r10
	addq	$8, %r11
	cmpq	%rax, %r10		# exactly m iterations
	jne	.Lk_vec
	vmovdqu	%ymm2, (%r8)		# store C[i, j..j+3]
	addq	$32, %r8
	addq	$4, %rbp
	vpaddq	%ymm8, %ymm6, %ymm6	# indices += 4*m
	decq	%r9
	jne	.Lvec_block

	# ---- scalar tail: remaining 0..3 columns, all with j <= i ----
.Ltail_check:
	cmpq	%rbx, %rbp
	ja	.Lrow_end		# nothing left if j > i
	movq	%rbp, %rax
	imulq	%rsi, %rax
	leaq	(%rcx,%rax,8), %r14	# r14 = A + 8*j*m (row j of A)
.Ltail_loop:
	movq	%r13, %r10		# r10 -> A[i, k]
	movq	%r14, %r11		# r11 -> A[j, k]
	leaq	(%r13,%r15), %rax	# end of A row i
	vmovsd	(%r8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2	# acc = beta * C[i,j]
.Lk_scalar:
	vmovsd	(%r10), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * A[i,k]
	vmulsd	(%r11), %xmm4, %xmm4	# * A[j,k]
	vaddsd	%xmm4, %xmm2, %xmm2
	addq	$8, %r10
	addq	$8, %r11
	cmpq	%rax, %r10		# exactly m iterations
	jne	.Lk_scalar
	vmovsd	%xmm2, (%r8)		# store C[i,j]
	addq	$8, %r8
	incq	%rbp
	addq	%r15, %r14		# next row of A
	cmpq	%rbx, %rbp
	jbe	.Ltail_loop		# while j <= i

.Lrow_end:
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lrow_loop		# while i < n

	vzeroupper
	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
