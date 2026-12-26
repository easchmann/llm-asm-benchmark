	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# After the six pushes, B, C, and D are at 56, 64, and 72(%rsp).
	movq	56(%rsp), %r10		# B

	vbroadcastsd	%xmm0, %ymm15	# alpha in every lane
	vbroadcastsd	%xmm1, %ymm14	# beta in every lane

	movq	%r9, %r13		# current A row
	movq	%r8, %r14		# current tmp row
	leaq	0(,%rsi,8), %r11	# nj * 8
	movq	%rsi, %r12
	andq	$-4, %r12		# vectorized column limit
	xorl	%r15d, %r15d		# i = 0

	# tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
.Ltmp_row:
	xorl	%ebx, %ebx		# j = 0

.Ltmp_vec_j:
	cmpq	%r12, %rbx
	jae	.Ltmp_scalar_j

	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r10,%rbx,8), %rax	# &B[0][j]
	xorl	%ebp, %ebp		# k = 0

.Ltmp_vec_k:
	vbroadcastsd	(%r13,%rbp,8), %ymm1
	vmovupd	(%rax), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%r11, %rax		# next row of B
	incq	%rbp
	cmpq	%rdx, %rbp
	jb	.Ltmp_vec_k

	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%rbx,8)
	addq	$4, %rbx
	jmp	.Ltmp_vec_j

.Ltmp_scalar_j:
	cmpq	%rsi, %rbx
	jae	.Ltmp_row_done

	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r10,%rbx,8), %rax
	xorl	%ebp, %ebp

.Ltmp_scalar_k:
	vmovsd	(%r13,%rbp,8), %xmm1
	vmulsd	(%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%r11, %rax
	incq	%rbp
	cmpq	%rdx, %rbp
	jb	.Ltmp_scalar_k

	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rbx,8)
	incq	%rbx
	jmp	.Ltmp_scalar_j

.Ltmp_row_done:
	leaq	(%r13,%rdx,8), %r13	# advance A by nk elements
	addq	%r11, %r14		# advance tmp by nj elements
	incq	%r15
	cmpq	%rdi, %r15
	jb	.Ltmp_row

	# Set up for D[i][j] = beta*D[i][j]
	#                     + sum_k tmp[i][k]*C[k][j].
	movq	64(%rsp), %r10		# C
	movq	72(%rsp), %r9		# current D row
	movq	%r8, %r14		# current tmp row
	movq	%r11, %rdx		# nj * 8, for advancing tmp rows
	leaq	0(,%rcx,8), %r11	# nl * 8
	movq	%rcx, %r12
	andq	$-4, %r12
	xorl	%r15d, %r15d		# i = 0

.Lout_row:
	xorl	%ebx, %ebx		# j = 0

.Lout_vec_j:
	cmpq	%r12, %rbx
	jae	.Lout_scalar_j

	vmovupd	(%r9,%rbx,8), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0
	leaq	(%r10,%rbx,8), %rax	# &C[0][j]
	xorl	%ebp, %ebp		# k = 0

.Lout_vec_k:
	vbroadcastsd	(%r14,%rbp,8), %ymm1
	vmovupd	(%rax), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%r11, %rax		# next row of C
	incq	%rbp
	cmpq	%rsi, %rbp
	jb	.Lout_vec_k

	vmovupd	%ymm0, (%r9,%rbx,8)
	addq	$4, %rbx
	jmp	.Lout_vec_j

.Lout_scalar_j:
	cmpq	%rcx, %rbx
	jae	.Lout_row_done

	vmovsd	(%r9,%rbx,8), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	leaq	(%r10,%rbx,8), %rax
	xorl	%ebp, %ebp

.Lout_scalar_k:
	vmovsd	(%r14,%rbp,8), %xmm1
	vmulsd	(%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%r11, %rax
	incq	%rbp
	cmpq	%rsi, %rbp
	jb	.Lout_scalar_k

	vmovsd	%xmm0, (%r9,%rbx,8)
	incq	%rbx
	jmp	.Lout_scalar_j

.Lout_row_done:
	addq	%rdx, %r14		# advance tmp by nj elements
	addq	%r11, %r9		# advance D by nl elements
	incq	%r15
	cmpq	%rdi, %r15
	jb	.Lout_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
