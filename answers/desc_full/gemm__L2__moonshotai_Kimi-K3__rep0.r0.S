	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	# System V args:
	#   rdi = ni, rsi = nj, rdx = nk
	#   xmm0 = alpha, xmm1 = beta
	#   rcx = C, r8 = A, r9 = B
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# ymm4 = alpha (all lanes), ymm5 = beta (all lanes)
	vbroadcastsd	%xmm0, %ymm4
	vbroadcastsd	%xmm1, %ymm5

	# r15 = nj * 8 (row stride of B and C in bytes)
	movq	%rsi, %r15
	shlq	$3, %r15

	xorq	%r10, %r10		# i = 0
	testq	%rdi, %rdi
	jle	.Ldone

.Li_loop:
	# r11 = Crow = C + i*nj*8
	movq	%r10, %rax
	imulq	%rsi, %rax
	leaq	(%rcx,%rax,8), %r11
	# rbx = Arow = A + i*nk*8
	movq	%r10, %rax
	imulq	%rdx, %rax
	leaq	(%r8,%rax,8), %rbx

	# ---- C[i][j] *= beta for all j ----
	xorq	%r14, %r14		# j = 0
.Lscale4:
	leaq	4(%r14), %rax
	cmpq	%rsi, %rax
	jg	.Lscale1
	vmulpd	(%r11,%r14,8), %ymm5, %ymm0
	vmovupd	%ymm0, (%r11,%r14,8)
	addq	$4, %r14
	jmp	.Lscale4
.Lscale1:
	cmpq	%rsi, %r14
	jge	.Lscaled
	vmovsd	(%r11,%r14,8), %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r14,8)
	incq	%r14
	jmp	.Lscale1
.Lscaled:

	# ---- for k: C[i][:] += alpha*A[i][k] * B[k][:] ----
	xorq	%r12, %r12		# k = 0
	movq	%r9, %r13		# Brow = B
	testq	%rdx, %rdx
	jle	.Lnext_i

.Lk_loop:
	# xmm0 = alpha * A[i][k], broadcast to ymm3
	vmovsd	(%rbx,%r12,8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vbroadcastsd	%xmm0, %ymm3

	xorq	%r14, %r14		# j = 0
.Lj4:
	leaq	4(%r14), %rax
	cmpq	%rsi, %rax
	jg	.Lj1
	vmovupd	(%r13,%r14,8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	(%r11,%r14,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r11,%r14,8)
	addq	$4, %r14
	jmp	.Lj4
.Lj1:
	cmpq	%rsi, %r14
	jge	.Lnext_k
	vmovsd	(%r13,%r14,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r11,%r14,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r11,%r14,8)
	incq	%r14
	jmp	.Lj1
.Lnext_k:
	addq	%r15, %r13		# Brow += nj (elements)
	incq	%r12
	cmpq	%rdx, %r12
	jl	.Lk_loop

.Lnext_i:
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Li_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemm, .-gemm
