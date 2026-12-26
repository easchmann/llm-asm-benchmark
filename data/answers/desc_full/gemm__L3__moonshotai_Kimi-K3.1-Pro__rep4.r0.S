	.text
	.p2align 4
	.globl gemm
	.type gemm, @function
gemm:
	# Arguments:
	#   rdi = ni, rsi = nj, rdx = nk
	#   xmm0 = alpha, xmm1 = beta
	#   rcx = C, r8 = A, r9 = B
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# remaining rows
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# current C row
	movq	%r8, %rbx		# current A row
	movq	%r9, %rbp		# B base

	vbroadcastsd	%xmm0, %ymm14	# alpha in all four lanes
	vbroadcastsd	%xmm1, %ymm15	# beta in all four lanes

	movq	%r13, %r8
	shlq	$3, %r8			# B/C row stride in bytes

	movq	%r13, %r9
	andq	$-16, %r9		# end of 16-column blocks
	movq	%r13, %rsi
	andq	$-8, %rsi		# end of 8-column blocks
	movq	%r13, %rax
	andq	$-4, %rax		# end of 4-column blocks

.Lgemm_rows:
	xorl	%r10d, %r10d		# column index j

	cmpq	%r9, %r10
	jae	.Lgemm_after16

	# Sixteen columns at a time, using four independent accumulators.
	.p2align 4
.Lgemm_vec16:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rbx, %rdi		# A element pointer
	leaq	(%rbp,%r10,8), %r11	# B element pointer
	movq	%r14, %rdx		# k count

	.p2align 4
.Lgemm_k16:
	vbroadcastsd	(%rdi), %ymm4

	vmovupd	0(%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	vmovupd	32(%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	96(%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$8, %rdi
	addq	%r8, %r11
	decq	%rdx
	jne	.Lgemm_k16

	vmulpd	%ymm14, %ymm0, %ymm0
	vmovupd	0(%r15,%r10,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, 0(%r15,%r10,8)

	vmulpd	%ymm14, %ymm1, %ymm1
	vmovupd	32(%r15,%r10,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%r15,%r10,8)

	vmulpd	%ymm14, %ymm2, %ymm2
	vmovupd	64(%r15,%r10,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	%ymm2, 64(%r15,%r10,8)

	vmulpd	%ymm14, %ymm3, %ymm3
	vmovupd	96(%r15,%r10,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, 96(%r15,%r10,8)

	addq	$16, %r10
	cmpq	%r9, %r10
	jb	.Lgemm_vec16

.Lgemm_after16:
	cmpq	%rsi, %r10
	jae	.Lgemm_after8

	# One possible eight-column block.
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	movq	%rbx, %rdi
	leaq	(%rbp,%r10,8), %r11
	movq	%r14, %rdx

	.p2align 4
.Lgemm_k8:
	vbroadcastsd	(%rdi), %ymm4

	vmovupd	0(%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	vmovupd	32(%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	addq	$8, %rdi
	addq	%r8, %r11
	decq	%rdx
	jne	.Lgemm_k8

	vmulpd	%ymm14, %ymm0, %ymm0
	vmovupd	0(%r15,%r10,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, 0(%r15,%r10,8)

	vmulpd	%ymm14, %ymm1, %ymm1
	vmovupd	32(%r15,%r10,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%r15,%r10,8)

	addq	$8, %r10

.Lgemm_after8:
	cmpq	%rax, %r10
	jae	.Lgemm_after4

	# One possible four-column block.
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rbx, %rdi
	leaq	(%rbp,%r10,8), %r11
	movq	%r14, %rdx

	.p2align 4
.Lgemm_k4:
	vbroadcastsd	(%rdi), %ymm4
	vmovupd	(%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	addq	$8, %rdi
	addq	%r8, %r11
	decq	%rdx
	jne	.Lgemm_k4

	vmulpd	%ymm14, %ymm0, %ymm0
	vmovupd	(%r15,%r10,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r15,%r10,8)

	addq	$4, %r10

.Lgemm_after4:
	cmpq	%r13, %r10
	jae	.Lgemm_row_done

	# Zero to three scalar columns remain.
	.p2align 4
.Lgemm_scalar:
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%rbx, %rdi
	leaq	(%rbp,%r10,8), %r11
	movq	%r14, %rdx

	.p2align 4
.Lgemm_kscalar:
	vmovsd	(%rdi), %xmm4
	vmulsd	(%r11), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	addq	$8, %rdi
	addq	%r8, %r11
	decq	%rdx
	jne	.Lgemm_kscalar

	vmulsd	%xmm14, %xmm0, %xmm0
	vmulsd	(%r15,%r10,8), %xmm15, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%r10,8)

	incq	%r10
	cmpq	%r13, %r10
	jb	.Lgemm_scalar

.Lgemm_row_done:
	leaq	(%rbx,%r14,8), %rbx	# next A row
	leaq	(%r15,%r13,8), %r15	# next C row
	decq	%r12
	jne	.Lgemm_rows

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
