/* call-id: 775474 */
/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 *   x1 = x1 + A * y_1
 *   x2 = x2 + A^T * y_2      (A is n x n, row-major)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * The two updates are fused over rows: for each row i we walk the row
 * once, accumulating the dot product for x1[i] while simultaneously
 * adding A[i][j] * y_2[i] into x2[j].
 */

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	testq	%rdi, %rdi
	jle	.Lret

	movq	%rdi, %rbx
	andq	$-8, %rbx		# rbx = n rounded down to multiple of 8
	movq	%rdi, %r12
	andq	$-4, %r12		# r12 = n rounded down to multiple of 4
	leaq	(,%rdi,8), %r13		# r13 = row stride in bytes (8*n)
	movq	%r9, %r11		# r11 = pointer to row A[i]

	xorl	%r10d, %r10d		# i = 0
	.p2align	4
.Louter:
	vbroadcastsd (%r8,%r10,8), %ymm5	# ymm5 = y_2[i] splat
	vxorpd	%ymm0, %ymm0, %ymm0		# dot accumulators for x1[i]
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%xmm4, %xmm4, %xmm4		# scalar dot accumulator
	xorl	%eax, %eax			# j = 0

	.p2align	4
.Lloop8:					# 8 elements per iteration
	cmpq	%rbx, %rax
	jae	.Ltry4
	vmovupd	(%r11,%rax,8), %ymm2		# A[i][j..j+3]
	vmovupd	32(%r11,%rax,8), %ymm3		# A[i][j+4..j+7]
	vmovupd	(%rcx,%rax,8), %ymm6		# y_1[j..j+3]
	vmovupd	32(%rcx,%rax,8), %ymm7		# y_1[j+4..j+7]
	vmulpd	%ymm2, %ymm6, %ymm6
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm6, %ymm0, %ymm0		# acc += A[i][j]*y_1[j]
	vaddpd	%ymm7, %ymm1, %ymm1
	vmovupd	(%rdx,%rax,8), %ymm6		# x2[j..j+3]
	vmovupd	32(%rdx,%rax,8), %ymm7		# x2[j+4..j+7]
	vmulpd	%ymm5, %ymm2, %ymm2		# A[i][j] * y_2[i]
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm6, %ymm6
	vaddpd	%ymm3, %ymm7, %ymm7
	vmovupd	%ymm6, (%rdx,%rax,8)		# x2[j] += A[i][j]*y_2[i]
	vmovupd	%ymm7, 32(%rdx,%rax,8)
	addq	$8, %rax
	jmp	.Lloop8

.Ltry4:						# one possible 4-element chunk
	cmpq	%r12, %rax
	jae	.Lscalar_check
	vmovupd	(%r11,%rax,8), %ymm2
	vmovupd	(%rcx,%rax,8), %ymm6
	vmulpd	%ymm2, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmovupd	(%rdx,%rax,8), %ymm6
	vmulpd	%ymm5, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmovupd	%ymm6, (%rdx,%rax,8)
	addq	$4, %rax

.Lscalar_check:					# scalar tail (0..3 elements)
	cmpq	%rdi, %rax
	jae	.Lreduce
	.p2align	4
.Lscalar:
	vmovsd	(%r11,%rax,8), %xmm2		# A[i][j]
	vmovsd	(%rcx,%rax,8), %xmm3		# y_1[j]
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4		# acc += A[i][j]*y_1[j]
	vmovsd	(%rdx,%rax,8), %xmm3		# x2[j]
	vmulsd	%xmm2, %xmm5, %xmm6		# A[i][j] * y_2[i]
	vaddsd	%xmm3, %xmm6, %xmm6
	vmovsd	%xmm6, (%rdx,%rax,8)		# x2[j] += ...
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lscalar

.Lreduce:
	# horizontal sum of the two 4-wide accumulators, plus scalar part
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0		# low lane = total dot product
	vaddsd	%xmm4, %xmm0, %xmm0
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0	# x1[i] += dot
	vmovsd	%xmm0, (%rsi,%r10,8)

	addq	%r13, %r11			# advance to next row of A
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Louter

	vzeroupper
.Lret:
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
