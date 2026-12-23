	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Preserve the arguments and set up the loop state.
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = current x1 element
	movq	%rdx, %r14		# r14 = x2 base
	movq	%rcx, %r15		# r15 = y_1 base
	movq	%r8, %rbx		# rbx = current y_2 element
	movq	%r9, %rbp		# rbp = A base
	movq	%rbp, %r10		# r10 = current A row

	leaq	0(,%rdi,8), %r9		# r9 = row stride in bytes
	movq	%rdi, %r8
	andq	$-4, %r8		# r8 = n rounded down to a multiple of 4
					# rdi remains the outer-loop row count

.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	# four dot-product partial sums
	vbroadcastsd (%rbx), %ymm3	# y_2[i] in every lane
	xorl	%eax, %eax		# j = 0

.Lvector_loop:
	cmpq	%r8, %rax
	jae	.Lreduce_dot

	vmovupd	(%r10,%rax,8), %ymm1	# A[i][j..j+3]
	vmovupd	(%r15,%rax,8), %ymm2	# y_1[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmulpd	%ymm3, %ymm1, %ymm1	# A[i][j..j+3] * y_2[i]
	vmovupd	(%r14,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce_dot:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# scalar dot product in xmm0[0]

.Lscalar_tail:
	cmpq	%r12, %rax
	jae	.Lfinish_row

	vmovsd	(%r10,%rax,8), %xmm1	# A[i][j]
	vmulsd	(%r15,%rax,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	vmulsd	%xmm3, %xmm1, %xmm1	# A[i][j] * y_2[i]
	vmovsd	(%r14,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rax,8)

	incq	%rax
	jmp	.Lscalar_tail

.Lfinish_row:
	vmovsd	(%r13), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13)

	addq	%r9, %r10		# next row of A
	addq	$8, %r13		# next x1 element
	addq	$8, %rbx		# next y_2 element
	decq	%rdi
	jnz	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
