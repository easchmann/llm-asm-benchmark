	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	# Arguments:
	#   rdi = m (rows of A, rows of B)
	#   rsi = n (cols of B)
	#   xmm0 = alpha
	#   rcx = A (m x m, row-major, unit lower triangular)
	#   r8 = B (m x n, row-major)

	# We compute B = alpha * A^T * B.
	# Since A is unit lower triangular, A^T is unit upper triangular.
	# Thus, for i = m-1 down to 0:
	#   B[i,:] = alpha * (B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:])

	# Check for degenerate input
	cmpq	$1, %rdi
	jl	.Ldone
	cmpq	$1, %rsi
	jl	.Ldone

	# alpha = broadcast
	vbroadcastsd	%xmm0, %ymm15

	# r12 = i = m - 1
	movq	%rdi, %r12
	decq	%r12

	# r14 = n * 8 (byte stride between rows of B)
	movq	%rsi, %r14
	salq	$3, %r14

.Li_loop:
	# r13 = k = i + 1
	movq	%r12, %r13
	incq	%r13

	cmpq	%rdi, %r13
	jge	.Li_scale

	cmpq	$1, %rsi
	je	.Lk_loop_scalar

.Lk_loop:
	# r10 = pointer to B[i, 0]
	movq	%r12, %r10
	imulq	%r14, %r10
	addq	%r8, %r10

	# r11 = pointer to B[k, 0]
	movq	%r13, %r11
	imulq	%r14, %r11
	addq	%r8, %r11

	# r15 = pointer to A[k, i] (element at row k, col i of A)
	movq	%r13, %r15
	imulq	%rdi, %r15
	addq	%r12, %r15
	vmovsd	(%rcx, %r15, 8), %xmm1
	vbroadcastsd	%xmm1, %ymm1

	# Vector loop over j (4 doubles at a time)
	movq	%rsi, %rdx
	xorl	%eax, %eax
	cmpq	$4, %rdx
	jl	.Lj_scalar_rem

.Lj_vector:
	vmovupd	(%r10, %rax, 8), %ymm2
	vmulpd	(%r11, %rax, 8), %ymm1, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r10, %rax, 8)
	addq	$4, %rax
	cmpq	%rdx, %rax
	jle	.Lj_vector

.Lj_scalar_rem:
	cmpq	%rdx, %rax
	jge	.Lk_next

.Lj_scalar_loop:
	vmovsd	(%r10, %rax, 8), %xmm2
	vmovsd	(%r11, %rax, 8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r10, %rax, 8)
	incq	%rax
	cmpq	%rdx, %rax
	jl	.Lj_scalar_loop

.Lk_next:
	incq	%r13
	cmpq	%rdi, %r13
	jl	.Lk_loop
	jmp	.Li_scale

.Lk_loop_scalar:
	# n == 1 case: B is a column vector
	# r10 = &B[i]
	movq	%r12, %r10
	leaq	(%r8, %r10, 8), %r10

	# r11 = &B[k]
	movq	%r13, %r11
	leaq	(%r8, %r11, 8), %r11

	# A[k, i]
	movq	%r13, %r15
	imulq	%rdi, %r15
	addq	%r12, %r15
	vmovsd	(%rcx, %r15, 8), %xmm1

.Lk_scalar_1_base:
	vmovsd	(%r10), %xmm2
	vmovsd	(%r11), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r10)

	incq	%r13
	cmpq	%rdi, %r13
	jge	.Li_scale

	# Reload A[k, i] and B pointers for next k
	movq	%r13, %r11
	leaq	(%r8, %r11, 8), %r11
	movq	%r13, %r15
	imulq	%rdi, %r15
	addq	%r12, %r15
	vmovsd	(%rcx, %r15, 8), %xmm1
	jmp	.Lk_scalar_1_base

.Li_scale:
	# Scale B[i, :] by alpha
	# r10 = &B[i, 0]
	movq	%r12, %r10
	imulq	%r14, %r10
	addq	%r8, %r10

	movq	%rsi, %rdx
	xorl	%eax, %eax

	cmpq	$4, %rdx
	jl	.Lscale_scalar_rem

.Lscale_vector:
	vmovupd	(%r10, %rax, 8), %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vmovupd	%ymm2, (%r10, %rax, 8)
	addq	$4, %rax
	cmpq	%rdx, %rax
	jle	.Lscale_vector

.Lscale_scalar_rem:
	cmpq	%rdx, %rax
	jge	.Li_next

.Lscale_scalar_loop:
	vmovsd	(%r10, %rax, 8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%r10, %rax, 8)
	incq	%rax
	cmpq	%rdx, %rax
	jl	.Lscale_scalar_loop

.Li_next:
	decq	%r12
	jns	.Li_loop

.Ldone:
	vzeroupper
	ret

	.size	trmm, .-trmm
