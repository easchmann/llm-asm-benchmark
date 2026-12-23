	.globl	gemm
	.text
	.type	gemm, @function
	.p2align	4
gemm:
	.cfi_startproc
	pushq	%rbp
	.cfi_def_cfa_offset 16
	.cfi_offset %rbp, -16
	movq	%rsp, %rbp
	.cfi_def_cfa_register %rbp

	# Save original nk and nj on stack before clobbering
	pushq	%rdx			# nk
	pushq	%rsi			# nj
	pushq	%rdi			# ni

	movsd	%xmm0, %xmm12		# alpha
	movsd	%xmm1, %xmm13		# beta

	movq	16(%rbp), %rcx		# C
	movq	24(%rbp), %r9		# A
	movq	32(%rbp), %rdx		# B

	# strides
	# stride_BC = 8*nj -> rbx
	leaq	(%rsi,%rsi,2), %rax	# 3*nj
	addq	%rsi, %rax		# 4*nj
	leaq	(%rax,%rax), %rbx	# 8*nj
	# stride_A = 8*nk -> r14 (but we overwrite the stack value if we want to; keep nk with r8)
	movq	%rdx, %r8		# r8 = B; but we lose nk!
	# Reload nk
	popq	%r15
	popq	%r10
	popq	%r11
	movq	%r15, %r8		# nk (we can get it back)

	# Actually simpler: don't push; just use rdi as ni
	# Let me restart entirely.
