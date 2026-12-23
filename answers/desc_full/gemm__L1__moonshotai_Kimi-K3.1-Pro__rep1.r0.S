	.text
	.p2align	4
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments:
	#   rdi = ni, rsi = nj, rdx = nk
	#   xmm0 = alpha, xmm1 = beta
	#   rcx = C, r8 = A, r9 = B
	movq	%rdi, %r15		# number of rows remaining

	movq	%rsi, %rbx
	andq	$-4, %rbx		# columns covered by 4-wide vectors
	movq	%rsi, %r12
	andq	$-16, %r12		# columns covered by 16-column blocks

	vbroadcastsd	%xmm0, %ymm0	# alpha in all four lanes
	vbroadcastsd	%xmm1, %ymm1	# beta in all four lanes

.Lrow_loop:
	# Scale the current row of C by beta.
	xorl	%eax, %eax		# j

.Lscale_16:
	cmpq	%r12, %rax
	jae	.Lscale_4

	vmovupd	(%rcx,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%rax,8)

	vmovupd	32(%rcx,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, 32(%rcx,%rax,8)

	vmovupd	64(%rcx,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, 64(%rcx,%rax,8)

	vmovupd	96(%rcx,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, 96(%rcx,%rax,8)

	addq	$16, %rax
	jmp	.Lscale_16

.Lscale_4:
	cmpq	%rbx, %rax
	jae	.Lscale_tail

	vmovupd	(%rcx,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lscale_4

.Lscale_tail:
	cmpq	%rsi, %rax
	jae	.Lrow_scaled

	vmovsd	(%rcx,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lscale_tail

.Lrow_scaled:
	movq	%rdx, %r13		# k iterations remaining
	movq	%r9, %r14		# pointer to B[k][0]

.Lk_loop:
	# Form alpha * A[i][k] once, then broadcast it.
	vmovsd	(%r8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax		# j

.Lupdate_16:
	cmpq	%r12, %rax
	jae	.Lupdate_4

	vmovupd	(%rcx,%rax,8), %ymm3
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)

	vmovupd	32(%rcx,%rax,8), %ymm3
	vmovupd	32(%r14,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, 32(%rcx,%rax,8)

	vmovupd	64(%rcx,%rax,8), %ymm3
	vmovupd	64(%r14,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, 64(%rcx,%rax,8)

	vmovupd	96(%rcx,%rax,8), %ymm3
	vmovupd	96(%r14,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, 96(%rcx,%rax,8)

	addq	$16, %rax
	jmp	.Lupdate_16

.Lupdate_4:
	cmpq	%rbx, %rax
	jae	.Lupdate_tail

	vmovupd	(%rcx,%rax,8), %ymm3
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lupdate_4

.Lupdate_tail:
	cmpq	%rsi, %rax
	jae	.Lk_done

	vmovsd	(%r14,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rcx,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lupdate_tail

.Lk_done:
	addq	$8, %r8			# next element of the current A row
	leaq	(%r14,%rsi,8), %r14	# next row of B
	decq	%r13
	jne	.Lk_loop

	# A already points to the next row; advance C to its next row.
	leaq	(%rcx,%rsi,8), %rcx
	decq	%r15
	jne	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
