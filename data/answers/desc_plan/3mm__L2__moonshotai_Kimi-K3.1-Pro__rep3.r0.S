	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$48, %rsp

	# Save the register arguments and E.
	movq	%rdi, -48(%rbp)		# ni
	movq	%rsi, -56(%rbp)		# nj
	movq	%rdx, -64(%rbp)		# nk
	movq	%rcx, -72(%rbp)		# nl
	movq	%r8,  -80(%rbp)		# nm
	movq	%r9,  -88(%rbp)		# E

	#
	# Stage 1: E = A * B
	# E is ni x nj, and the reduction length is nk.
	#
	movq	-48(%rbp), %r12		# output rows remaining: ni
	movq	16(%rbp), %r13		# current A row
	movq	-88(%rbp), %r14		# current E row
	movq	-56(%rbp), %r10		# W = nj
	movq	%r10, %r15
	shlq	$3, %r15		# 8*nj: B and E row stride
	movq	-64(%rbp), %rbx		# R = nk
	movq	24(%rbp), %r9		# B base
	movq	%r10, %r11
	andq	$-4, %r11		# W4

.L_e_row:
	xorl	%edi, %edi		# output column c

.L_e_vector_test:
	cmpq	%r11, %rdi
	jge	.L_e_tail_test

	movq	%r13, %rdx		# A row cursor
	leaq	(%r9,%rdi,8), %rcx	# B cursor
	movq	%rbx, %r8		# reduction counter
	vxorpd	%ymm0, %ymm0, %ymm0

.L_e_vector_reduce:
	vbroadcastsd (%rdx), %ymm2
	vmovupd	(%rcx), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$8, %rdx
	addq	%r15, %rcx
	decq	%r8
	jne	.L_e_vector_reduce

	leaq	(%r14,%rdi,8), %rax
	vmovupd	%ymm0, (%rax)
	addq	$4, %rdi
	jmp	.L_e_vector_test

.L_e_tail_test:
	cmpq	%r10, %rdi
	jge	.L_e_row_done

	movq	%r13, %rdx		# A row cursor
	leaq	(%r9,%rdi,8), %rcx	# B cursor
	movq	%rbx, %r8		# reduction counter
	vxorpd	%xmm0, %xmm0, %xmm0

.L_e_tail_reduce:
	vmovsd	(%rdx), %xmm2
	vmovsd	(%rcx), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rdx
	addq	%r15, %rcx
	decq	%r8
	jne	.L_e_tail_reduce

	leaq	(%r14,%rdi,8), %rax
	vmovsd	%xmm0, (%rax)
	incq	%rdi
	jmp	.L_e_tail_test

.L_e_row_done:
	movq	%rbx, %rax
	shlq	$3, %rax		# 8*nk: A row stride
	addq	%rax, %r13
	addq	%r15, %r14
	decq	%r12
	jne	.L_e_row

	#
	# Stage 2: F = C * D
	# F is nj x nl, and the reduction length is nm.
	#
	movq	-56(%rbp), %r12		# output rows remaining: nj
	movq	40(%rbp), %r13		# current C row
	movq	32(%rbp), %r14		# current F row
	movq	-72(%rbp), %r10		# W = nl
	movq	%r10, %r15
	shlq	$3, %r15		# 8*nl: D and F row stride
	movq	-80(%rbp), %rbx		# R = nm
	movq	48(%rbp), %r9		# D base
	movq	%r10, %r11
	andq	$-4, %r11		# W4

.L_f_row:
	xorl	%edi, %edi

.L_f_vector_test:
	cmpq	%r11, %rdi
	jge	.L_f_tail_test

	movq	%r13, %rdx		# C row cursor
	leaq	(%r9,%rdi,8), %rcx	# D cursor
	movq	%rbx, %r8
	vxorpd	%ymm0, %ymm0, %ymm0

.L_f_vector_reduce:
	vbroadcastsd (%rdx), %ymm2
	vmovupd	(%rcx), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$8, %rdx
	addq	%r15, %rcx
	decq	%r8
	jne	.L_f_vector_reduce

	leaq	(%r14,%rdi,8), %rax
	vmovupd	%ymm0, (%rax)
	addq	$4, %rdi
	jmp	.L_f_vector_test

.L_f_tail_test:
	cmpq	%r10, %rdi
	jge	.L_f_row_done

	movq	%r13, %rdx
	leaq	(%r9,%rdi,8), %rcx
	movq	%rbx, %r8
	vxorpd	%xmm0, %xmm0, %xmm0

.L_f_tail_reduce:
	vmovsd	(%rdx), %xmm2
	vmovsd	(%rcx), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rdx
	addq	%r15, %rcx
	decq	%r8
	jne	.L_f_tail_reduce

	leaq	(%r14,%rdi,8), %rax
	vmovsd	%xmm0, (%rax)
	incq	%rdi
	jmp	.L_f_tail_test

.L_f_row_done:
	movq	%rbx, %rax
	shlq	$3, %rax		# 8*nm: C row stride
	addq	%rax, %r13
	addq	%r15, %r14
	decq	%r12
	jne	.L_f_row

	#
	# Stage 3: G = E * F
	# G is ni x nl, and the reduction length is nj.
	#
	movq	-48(%rbp), %r12		# output rows remaining: ni
	movq	-88(%rbp), %r13		# current E row
	movq	56(%rbp), %r14		# current G row
	movq	-72(%rbp), %r10		# W = nl
	movq	%r10, %r15
	shlq	$3, %r15		# 8*nl: F and G row stride
	movq	-56(%rbp), %rbx		# R = nj
	movq	32(%rbp), %r9		# F base
	movq	%r10, %r11
	andq	$-4, %r11		# W4

.L_g_row:
	xorl	%edi, %edi

.L_g_vector_test:
	cmpq	%r11, %rdi
	jge	.L_g_tail_test

	movq	%r13, %rdx		# E row cursor
	leaq	(%r9,%rdi,8), %rcx	# F cursor
	movq	%rbx, %r8
	vxorpd	%ymm0, %ymm0, %ymm0

.L_g_vector_reduce:
	vbroadcastsd (%rdx), %ymm2
	vmovupd	(%rcx), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$8, %rdx
	addq	%r15, %rcx
	decq	%r8
	jne	.L_g_vector_reduce

	leaq	(%r14,%rdi,8), %rax
	vmovupd	%ymm0, (%rax)
	addq	$4, %rdi
	jmp	.L_g_vector_test

.L_g_tail_test:
	cmpq	%r10, %rdi
	jge	.L_g_row_done

	movq	%r13, %rdx
	leaq	(%r9,%rdi,8), %rcx
	movq	%rbx, %r8
	vxorpd	%xmm0, %xmm0, %xmm0

.L_g_tail_reduce:
	vmovsd	(%rdx), %xmm2
	vmovsd	(%rcx), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rdx
	addq	%r15, %rcx
	decq	%r8
	jne	.L_g_tail_reduce

	leaq	(%r14,%rdi,8), %rax
	vmovsd	%xmm0, (%rax)
	incq	%rdi
	jmp	.L_g_tail_test

.L_g_row_done:
	movq	%rbx, %rax
	shlq	$3, %rax		# 8*nj: E row stride
	addq	%rax, %r13
	addq	%r15, %r14
	decq	%r12
	jne	.L_g_row

	vzeroupper
	addq	$48, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
