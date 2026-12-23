	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %rbp		# save n
	movq	%rsi, %rbx
	shlq	$3, %rbx		# row stride of B in bytes
	movq	%rdi, %r12
	shlq	$3, %r12		# row stride of A in bytes

	movq	%rdx, %r13
	addq	%r12, %r13		# &A[1][0]
	movq	%rcx, %r14		# current row of B
	xorq	%r15, %r15		# i

	# Replicate alpha into all four lanes of ymm4.
	vunpcklpd %xmm0, %xmm0, %xmm4
	vinsertf128 $1, %xmm4, %ymm4, %ymm4

.Lrow_loop:
	cmpq	%rdi, %r15
	jae	.Ldone

	movq	%r14, %r10		# destination pointer
	movq	%rbp, %r8		# remaining columns

.Lvector_check:
	cmpq	$4, %r8
	jb	.Lscalar_check

	vmovupd	(%r10), %ymm1		# accumulator = B[i][j:j+3]

	movq	%rdi, %rax
	subq	%r15, %rax
	decq	%rax			# number of lower rows k
	movq	%r13, %r9		# current A[k][i]
	leaq	(%r10,%rbx), %rcx	# current B[k][j:j+3]

	testq	%rax, %rax
	je	.Lvector_finish

.Lvector_k_loop:
	vbroadcastsd (%r9), %ymm2
	vmovupd	(%rcx), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	addq	%r12, %r9		# next k in A's column
	addq	%rbx, %rcx		# next row of B
	decq	%rax
	jne	.Lvector_k_loop

.Lvector_finish:
	vmulpd	%ymm4, %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)

	addq	$32, %r10
	subq	$4, %r8
	jmp	.Lvector_check

.Lscalar_check:
	testq	%r8, %r8
	je	.Lnext_row

.Lscalar_loop:
	vmovsd	(%r10), %xmm1		# accumulator = B[i][j]

	movq	%rdi, %rax
	subq	%r15, %rax
	decq	%rax			# number of lower rows k
	movq	%r13, %r9		# current A[k][i]
	leaq	(%r10,%rbx), %rcx	# current B[k][j]

	testq	%rax, %rax
	je	.Lscalar_finish

.Lscalar_k_loop:
	vmovsd	(%r9), %xmm2
	vmovsd	(%rcx), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1

	addq	%r12, %r9
	addq	%rbx, %rcx
	decq	%rax
	jne	.Lscalar_k_loop

.Lscalar_finish:
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r10)

	addq	$8, %r10
	decq	%r8
	jne	.Lscalar_loop

.Lnext_row:
	addq	%rbx, %r14		# next row of B
	leaq	8(%r13,%r12), %r13	# next column/lower-row start in A
	incq	%r15
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	trmm, .-trmm
