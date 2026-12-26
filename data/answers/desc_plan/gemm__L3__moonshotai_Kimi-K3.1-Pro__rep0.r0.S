	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Preserve the dimensions and matrix base pointers in callee-saved registers.
	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%r8, %rbx		# A
	movq	%r9, %rbp		# B

	movq	%rbx, %r10		# Current A row
	movq	%rcx, %r11		# Current C row

	leaq	0(, %rsi, 8), %r8	# B/C row stride: 8 * nj
	leaq	0(, %rdx, 8), %r9	# A row stride: 8 * nk

	movq	%r13, %r15
	andq	$-4, %r15		# vector_end = nj rounded down to a multiple of 4

	vbroadcastsd	%xmm0, %ymm14	# alpha in all four lanes
	vbroadcastsd	%xmm1, %ymm15	# beta in all four lanes

	xorl	%edi, %edi		# i = 0

.Lrow_loop:
	xorl	%esi, %esi		# j = 0

.Lvector_check:
	cmpq	%r15, %rsi
	jae	.Lscalar_check

	vxorpd	%ymm2, %ymm2, %ymm2	# Four accumulators
	movq	%r10, %rax		# &A[i,0]
	leaq	(%rbp, %rsi, 8), %rcx	# &B[0,j]
	xorl	%edx, %edx		# k = 0

.Lvector_k_loop:
	vbroadcastsd	(%rax), %ymm4
	vmovupd	(%rcx), %ymm3
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$8, %rax		# Next element of this A row
	addq	%r8, %rcx		# Same columns in the next B row
	incq	%rdx
	cmpq	%r14, %rdx
	jb	.Lvector_k_loop

	leaq	(%r11, %rsi, 8), %rcx	# &C[i,j]
	vmovupd	(%rcx), %ymm3
	vmulpd	%ymm14, %ymm2, %ymm2	# alpha * (A * B)
	vmulpd	%ymm15, %ymm3, %ymm3	# beta * old C
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx)

	addq	$4, %rsi
	jmp	.Lvector_check

.Lscalar_check:
	cmpq	%r13, %rsi
	jae	.Lrow_done

	vxorpd	%xmm2, %xmm2, %xmm2	# Scalar accumulator
	movq	%r10, %rax		# &A[i,0]
	leaq	(%rbp, %rsi, 8), %rcx	# &B[0,j]
	xorl	%edx, %edx		# k = 0

.Lscalar_k_loop:
	vmovsd	(%rax), %xmm4
	vmulsd	(%rcx), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	addq	$8, %rax
	addq	%r8, %rcx
	incq	%rdx
	cmpq	%r14, %rdx
	jb	.Lscalar_k_loop

	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * accumulator
	vmovsd	(%r11, %rsi, 8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * old C
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11, %rsi, 8)

	incq	%rsi
	jmp	.Lscalar_check

.Lrow_done:
	addq	%r9, %r10		# Next A row
	addq	%r8, %r11		# Next C row
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lrow_loop

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
