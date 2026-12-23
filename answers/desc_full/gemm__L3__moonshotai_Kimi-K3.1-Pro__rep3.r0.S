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

	# Save arguments in callee-saved registers.
	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# current row of C
	movq	%r8,  %rbx		# current row of A
	movq	%r9,  %rbp		# base of B

	# Broadcast alpha and beta to four doubles.
	vbroadcastsd	%xmm0, %ymm8
	vbroadcastsd	%xmm1, %ymm9

	movq	%r13, %rdi
	shlq	$3, %rdi		# nj * sizeof(double)

	movq	%r13, %r11
	andq	$-4, %r11		# largest multiple of 4 not exceeding nj

	xorl	%r10d, %r10d		# i = 0

.Louter_i:
	cmpq	%r12, %r10
	jge	.Ldone

	# Scale the current row of C by beta.
	xorl	%eax, %eax		# j = 0

.Lscale_vector:
	cmpq	%r11, %rax
	jge	.Lscale_scalar

	vmovupd	(%r15,%rax,8), %ymm0
	vmulpd	%ymm9, %ymm0, %ymm0
	vmovupd	%ymm0, (%r15,%rax,8)

	addq	$4, %rax
	jmp	.Lscale_vector

.Lscale_scalar:
	cmpq	%r13, %rax
	jge	.Lstart_k

	vmovsd	(%r15,%rax,8), %xmm0
	vmulsd	%xmm9, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax,8)

	incq	%rax
	jmp	.Lscale_scalar

.Lstart_k:
	xorl	%edx, %edx		# k = 0
	movq	%rbp, %rsi		# current row of B

.Lloop_k:
	cmpq	%r14, %rdx
	jge	.Lnext_i

	# Broadcast alpha * A[i,k].
	vmovsd	(%rbx,%rdx,8), %xmm0
	vmulsd	%xmm8, %xmm0, %xmm0
	vbroadcastsd	%xmm0, %ymm1

	# C[i,j] += (alpha * A[i,k]) * B[k,j].
	xorl	%eax, %eax		# j = 0

.Lproduct_vector:
	cmpq	%r11, %rax
	jge	.Lproduct_scalar

	vmovupd	(%rsi,%rax,8), %ymm2
	vmovupd	(%r15,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r15,%rax,8)

	addq	$4, %rax
	jmp	.Lproduct_vector

.Lproduct_scalar:
	cmpq	%r13, %rax
	jge	.Lnext_k

	vmovsd	(%rsi,%rax,8), %xmm2
	vmovsd	(%r15,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r15,%rax,8)

	incq	%rax
	jmp	.Lproduct_scalar

.Lnext_k:
	incq	%rdx
	addq	%rdi, %rsi		# advance to the next row of B
	jmp	.Lloop_k

.Lnext_i:
	movq	%r14, %rax
	shlq	$3, %rax
	addq	%rax, %rbx		# advance A by nk doubles
	addq	%rdi, %r15		# advance C by nj doubles
	incq	%r10
	jmp	.Louter_i

.Ldone:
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
