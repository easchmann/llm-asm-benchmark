	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	# Prologue: save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments to callee-saved registers
	# ni -> %rbx, nj -> %r12, nk -> %r13, alpha -> %xmm0, beta -> %xmm1
	# C -> %r14, A -> %r15, B -> %rdi (initially, will move)
	movq	%rdi, %rbx	# ni
	movq	%rsi, %r12	# nj
	movq	%rdx, %r13	# nk
	# xmm0 = alpha, xmm1 = beta (preserve)
	movq	%xmm0, %rbp   # save alpha in GPR? better keep in xmm register but we need to use xmm regs.
	# Actually we can keep alpha and beta in xmm registers throughout if we are careful.
	# Let's store them in memory to be safe. Use stack space.
	subq	$32, %rsp
	movsd	%xmm0, (%rsp)	# alpha
	movsd	%xmm1, 8(%rsp)	# beta

	movq	%rcx, %r14	# C
	movq	%r8, %r15	# A
	movq	%r9, %rdi	# B (now in rdi)

	# Precompute row sizes (in bytes)
	# A row stride = nk * 8
	# B row stride = nj * 8
	# C row stride = nj * 8
	leaq	(%r13,%r13), %rax
	addq	%rax, %rax
	addq	%rax, %rax	# rax = nk * 8
	movq	%rax, 16(%rsp)	# A row stride in bytes

	leaq	(%r12,%r12), %rax
	addq	%rax, %rax
	addq	%rax, %rax	# rax = nj * 8
	movq	%rax, 24(%rsp)	# B/C row stride in bytes

	# Load alpha and beta broadcast
	vbroadcastsd (%rsp), %ymm15	# alpha
	vbroadcastsd 8(%rsp), %ymm14	# beta

	xorl	%eax, %eax	# i = 0
.Li:
	cmpq	%rbx, %rax
	jge	.Ldone

	# Row pointers
	# A_row = A + i * nk * 8
	# C_row = C + i * nj * 8
	imulq	16(%rsp), %rcx	# unused, careful
	# compute i * A_row_stride
	movq	%rax, %rsi
	imulq	16(%rsp), %rsi	# i * nk * 8
	addq	%r15, %rsi	# A_row = A + offset

	movq	%rax, %r8
	imulq	24(%rsp), %r8	# i * nj * 8
	addq	%r14, %r8	# C_row = C + offset

	# Scale C_row by beta
	movq	%r12, %rcx	# j counter
	movq	%r8, %rdx	# C pointer
	jmp	.Lscale_cmp
.Lscale:
	vmovups	(%rdx), %ymm0
	vfmadd213pd %ymm14, %ymm14, %ymm0 # wait, this is wrong. Just use vmulpd
	vmovups	(%rdx), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0
	vmovups	%ymm0, (%rdx)
	addq	$32, %rdx
	subq	$4, %rcx
.Lscale_cmp:
	cmpq	$4, %rcx
	jge	.Lscale

	# scalar tail for scaling
	jmp	.Lscale_tail_cmp
.Lscale_tail:
	movsd	(%rdx), %xmm0
	vmulsd	8(%rsp), %xmm0, %xmm0
	movsd	%xmm0, (%rdx)
	addq	$8, %rdx
.Lscale_tail_cmp:
	subq	$1, %rcx
	jge	.Lscale_tail

	# Multiply-accumulate loop
	xorl	%r9d, %r9d	# k = 0
	jmp	.Lk_cmp
.Lk:
	# Load alpha * A[i][k]
	movsd	(%rsi,%r9,8), %xmm2
	vmulsd	(%rsp), %xmm2, %xmm2
	vbroadcastsd %xmm2, %ymm8	# scalar factor

	# B row ptr
	movq	%rdi, %rdx
	imulq	%r9, %rcx	# wait, use a simpler index
	# B_row = B + k * nj * 8
	movq	%r9, %rcx
	imulq	24(%rsp), %rcx
	addq	%rdi, %rcx	# B_row pointer

	movq	%r12, %rbp	# j loop counter
	movq	%r8, %rdx	# C_row pointer (but rdx is overwritten, good)
	jmp	.Lj_cmp
.Lj:
	vmovaps	(%rdx), %ymm0	# C
	vmovaps	(%rcx), %ymm1	# B
	vfmadd231pd %ymm8, %ymm1, %ymm0	# C += factor * B
	vmovaps	%ymm0, (%rdx)
	addq	$32, %rdx
	addq	$32, %rcx
	subq	$4, %rbp
.Lj_cmp:
	cmpq	$4, %rbp
	jge	.Lj

	# scalar tail for j
	jmp	.Lj_tail_cmp
.Lj_tail:
	movsd	(%rdx), %xmm0
	movsd	(%rcx), %xmm1
	vfmadd231sd %xmm8, %xmm1, %xmm0
	movsd	%xmm0, (%rdx)
	addq	$8, %rdx
	addq	$8, %rcx
.Lj_tail_cmp:
	subq	$1, %rbp
	jge	.Lj_tail

	# Next k
	addq	$1, %r9
.Lk_cmp:
	cmpq	%r13, %r9
	jl	.Lk

	# Next i
	addq	$1, %rax
	jmp	.Li

.Ldone:
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	vzeroupper
	ret
	.size	gemm, .-gemm
