	.text
	.globl gemm
	.type gemm, @function

gemm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = ni
	movq	%rsi, %rbx		# rbx = nj
	movq	%rdx, %r13		# r13 = nk
	movq	%rcx, %r14		# r14 = C
	movq	%r8,  %r15		# r15 = A
	movq	%r9,  %r10		# r10 = B
	# alpha in %xmm0, beta in %xmm1

	movq	$0, %r11		# i = 0

.Lloop_i:
	cmpq	%r12, %r11
	je	.Ldone

	# C_row = C + i * nj * 8
	movq	%r11, %rcx
	imulq	%rbx, %rcx
	shlq	$3, %rcx
	addq	%r14, %rcx		# %rcx = pointer to C[i][0]

	# Scale C[i,:] by beta
	movq	$0, %rax		# j = 0

.Lscale_v:
	movq	%rax, %r8
	addq	$4, %r8
	cmpq	%rbx, %r8
	jg	.Lscale_s
	leaq	(%rcx, %rax, 8), %r8
	vmovupd	(%r8), %ymm2
	vbroadcastsd	%xmm1, %ymm1
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r8)
	addq	$4, %rax
	jmp	.Lscale_v

.Lscale_s:
	cmpq	%rbx, %rax
	jge	.Lp2
	leaq	(%rcx, %rax, 8), %r8
	movsd	(%r8), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%r8)
	addq	$1, %rax
	jmp	.Lscale_s

.Lp2:
	movq	$0, %r8		# k = 0

.Lloop_k:
	cmpq	%r13, %r8
	jge	.Lnext_i

	# Load A[i,k] * alpha
	movq	%r11, %r9
	imulq	%r13, %r9
	addq	%r8, %r9
	shlq	$3, %r9
	addq	%r15, %r9		# pointer to A[i][k]
	movsd	(%r9), %xmm2
	mulsd	%xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# B_row = B + k * nj * 8
	movq	%r8, %r9
	imulq	%rbx, %r9
	shlq	$3, %r9
	addq	%r10, %r9		# %r9 = pointer to B[k][0]

	movq	$0, %rax		# j = 0

.Lacc_v:
	movq	%rax, %r10
	addq	$4, %r10
	cmpq	%rbx, %r10
	jg	.Lacc_s
	leaq	(%r9, %rax, 8), %r10	# B_addr
	vmovupd	(%r10), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3

	leaq	(%rcx, %rax, 8), %r10	# C_addr
	vmovupd	(%r10), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r10)

	addq	$4, %rax
	jmp	.Lacc_v

.Lacc_s:
	cmpq	%rbx, %rax
	jge	.Lk_inc
	leaq	(%r9, %rax, 8), %r10
	movsd	(%r10), %xmm3
	mulsd	%xmm2, %xmm3

	leaq	(%rcx, %rax, 8), %r10
	movsd	(%r10), %xmm4
	addsd	%xmm3, %xmm4
	movsd	%xmm4, (%r10)

	addq	$1, %rax
	jmp	.Lacc_s

.Lk_inc:
	addq	$1, %r8
	jmp	.Lloop_k

.Lnext_i:
	addq	$1, %r11
	jmp	.Lloop_i

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
