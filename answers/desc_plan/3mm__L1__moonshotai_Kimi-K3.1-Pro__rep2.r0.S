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

	# Local slots:
	# -48(%rbp): ni    -56(%rbp): nj    -64(%rbp): nk
	# -72(%rbp): nl    -80(%rbp): nm    -88(%rbp): E
	movq	%rdi, -48(%rbp)
	movq	%rsi, -56(%rbp)
	movq	%rdx, -64(%rbp)
	movq	%rcx, -72(%rbp)
	movq	%r8,  -80(%rbp)
	movq	%r9,  -88(%rbp)

	#
	# Stage 1: E = A * B
	# M = ni, K = nk, N = nj
	#
	movq	16(%rbp), %r12		# current A row
	movq	24(%rbp), %r13		# B base
	movq	-88(%rbp), %r14		# current E row
	movq	-64(%rbp), %r15		# K = nk
	movq	%r15, %r8
	shlq	$3, %r8			# A row stride
	movq	-56(%rbp), %rbx
	shlq	$3, %rbx		# B/E row stride and rowBytes
	movq	%rbx, %rdx
	movq	%rbx, %rsi
	andq	$-32, %rsi		# vectorBytes
	movq	-48(%rbp), %rdi		# M = ni

.L_e_row:
	xorl	%r10d, %r10d

.L_e_vector_test:
	cmpq	%rsi, %r10
	jae	.L_e_scalar_test

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r12, %rax
	leaq	(%r13,%r10), %r9
	movq	%r15, %r11

.L_e_vector_k:
	vbroadcastsd	(%rax), %ymm1
	vmovupd	(%r9), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$8, %rax
	addq	%rbx, %r9
	decq	%r11
	jnz	.L_e_vector_k

	vmovupd	%ymm0, (%r14,%r10)
	addq	$32, %r10
	jmp	.L_e_vector_test

.L_e_scalar_test:
	cmpq	%rdx, %r10
	jae	.L_e_row_done

	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%r12, %rax
	leaq	(%r13,%r10), %r9
	movq	%r15, %r11

.L_e_scalar_k:
	vmovsd	(%rax), %xmm1
	vmulsd	(%r9), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	addq	%rbx, %r9
	decq	%r11
	jnz	.L_e_scalar_k

	vmovsd	%xmm0, (%r14,%r10)
	addq	$8, %r10
	jmp	.L_e_scalar_test

.L_e_row_done:
	addq	%r8, %r12
	addq	%rbx, %r14
	decq	%rdi
	jnz	.L_e_row

	#
	# Stage 2: F = C * D
	# M = nj, K = nm, N = nl
	#
	movq	40(%rbp), %r12		# current C row
	movq	48(%rbp), %r13		# D base
	movq	32(%rbp), %r14		# current F row
	movq	-80(%rbp), %r15		# K = nm
	movq	%r15, %r8
	shlq	$3, %r8			# C row stride
	movq	-72(%rbp), %rbx
	shlq	$3, %rbx		# D/F row stride and rowBytes
	movq	%rbx, %rdx
	movq	%rbx, %rsi
	andq	$-32, %rsi		# vectorBytes
	movq	-56(%rbp), %rdi		# M = nj

.L_f_row:
	xorl	%r10d, %r10d

.L_f_vector_test:
	cmpq	%rsi, %r10
	jae	.L_f_scalar_test

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r12, %rax
	leaq	(%r13,%r10), %r9
	movq	%r15, %r11

.L_f_vector_k:
	vbroadcastsd	(%rax), %ymm1
	vmovupd	(%r9), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$8, %rax
	addq	%rbx, %r9
	decq	%r11
	jnz	.L_f_vector_k

	vmovupd	%ymm0, (%r14,%r10)
	addq	$32, %r10
	jmp	.L_f_vector_test

.L_f_scalar_test:
	cmpq	%rdx, %r10
	jae	.L_f_row_done

	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%r12, %rax
	leaq	(%r13,%r10), %r9
	movq	%r15, %r11

.L_f_scalar_k:
	vmovsd	(%rax), %xmm1
	vmulsd	(%r9), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	addq	%rbx, %r9
	decq	%r11
	jnz	.L_f_scalar_k

	vmovsd	%xmm0, (%r14,%r10)
	addq	$8, %r10
	jmp	.L_f_scalar_test

.L_f_row_done:
	addq	%r8, %r12
	addq	%rbx, %r14
	decq	%rdi
	jnz	.L_f_row

	#
	# Stage 3: G = E * F
	# M = ni, K = nj, N = nl
	#
	movq	-88(%rbp), %r12		# current E row
	movq	32(%rbp), %r13		# F base
	movq	56(%rbp), %r14		# current G row
	movq	-56(%rbp), %r15		# K = nj
	movq	%r15, %r8
	shlq	$3, %r8			# E row stride
	movq	-72(%rbp), %rbx
	shlq	$3, %rbx		# F/G row stride and rowBytes
	movq	%rbx, %rdx
	movq	%rbx, %rsi
	andq	$-32, %rsi		# vectorBytes
	movq	-48(%rbp), %rdi		# M = ni

.L_g_row:
	xorl	%r10d, %r10d

.L_g_vector_test:
	cmpq	%rsi, %r10
	jae	.L_g_scalar_test

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r12, %rax
	leaq	(%r13,%r10), %r9
	movq	%r15, %r11

.L_g_vector_k:
	vbroadcastsd	(%rax), %ymm1
	vmovupd	(%r9), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$8, %rax
	addq	%rbx, %r9
	decq	%r11
	jnz	.L_g_vector_k

	vmovupd	%ymm0, (%r14,%r10)
	addq	$32, %r10
	jmp	.L_g_vector_test

.L_g_scalar_test:
	cmpq	%rdx, %r10
	jae	.L_g_row_done

	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%r12, %rax
	leaq	(%r13,%r10), %r9
	movq	%r15, %r11

.L_g_scalar_k:
	vmovsd	(%rax), %xmm1
	vmulsd	(%r9), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	addq	%rbx, %r9
	decq	%r11
	jnz	.L_g_scalar_k

	vmovsd	%xmm0, (%r14,%r10)
	addq	$8, %r10
	jmp	.L_g_scalar_test

.L_g_row_done:
	addq	%r8, %r12
	addq	%rbx, %r14
	decq	%rdi
	jnz	.L_g_row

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
