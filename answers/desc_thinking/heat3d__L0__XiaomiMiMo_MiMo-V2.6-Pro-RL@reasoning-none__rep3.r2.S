	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# tsteps
	movq	%rsi, %rbx		# n
	movq	%rdx, %r13		# A
	movq	%rcx, %r14		# B

	testq	%r12, %r12
	jle	.Ldone

	movq	$0, %r15		# t = 0
.Ltloop:
	cmpq	%r12, %r15
	jge	.Ldone

	# pass 1: src = A, dst = B
	movq	%r13, %rdi
	movq	%r14, %rsi
	call	.Lpass

	# pass 2: src = B, dst = A
	movq	%r14, %rdi
	movq	%r13, %rsi
	call	.Lpass

	incq	%r15
	jmp	.Ltloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	# ------------------------------------------------------------------
	# .Lpass: writes dst[i,j,k] for 1<=i,j,k<=n-2 using the neighbouring
	#        values of src.  src and dst must not overlap.
	#
	# Entry: %rdi = src base, %rsi = dst base, %rbx = n.
	# Clobbers: %rax, %rcx, %rdx, %rsi, %rdi, %r8-%r11, %xmm0-%xmm7.
	# Preserves: %rbx, %rbp, %r12-%r15.
	# ------------------------------------------------------------------
.Lpass:
	subq	$32, %rsp
	movq	%rdi, 0(%rsp)		# src base
	movq	%rsi, 8(%rsp)		# dst base

	movsd	.Lc125(%rip), %xmm8

	movq	%rbx, %r10
	imulq	%rbx, %r10
	shlq	$3, %r10		# plane stride  n*n*8
	movq	%rbx, %r11
	shlq	$3, %r11		# row stride    n*8
	movq	%r10, %r8
	negq	%r8			# -plane stride
	movq	%r11, %r9
	negq	%r9			# -row stride

	movq	$1, %rax		# i = 1
.Li:
	movq	%rbx, %rdx
	subq	$1, %rdx		# n-1
	cmpq	%rdx, %rax
	jge	.Lpass_ret

	# p_src = &src[i][1][1], p_dst = &dst[i][1][1]
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	imulq	%rbx, %rcx
	addq	%rbx, %rcx
	addq	$1, %rcx

	movq	0(%rsp), %rdi
	movq	8(%rsp), %rsi
	leaq	(%rdi, %rcx, 8), %rdi
	leaq	(%rsi, %rcx, 8), %rsi

	movq	$1, %rcx		# j = 1
.Lj:
	movq	%rbx, %rdx
	subq	$1, %rdx
	cmpq	%rdx, %rcx
	jge	.Li_next

	# end_excl = p_src + (n-2)*8 = p_src + row_stride - 16
	leaq	(%rdi, %r11, 1), %rdx
	subq	$16, %rdx

.Lk:
	cmpq	%rdx, %rdi
	je	.Lk_done

	movsd	(%rdi), %xmm0		# centre
	movsd	(%rdi, %r10, 1), %xmm1	# i+1
	movsd	(%rdi, %r8, 1), %xmm2	# i-1
	movsd	(%rdi, %r11, 1), %xmm3	# j+1
	movsd	(%rdi, %r9, 1), %xmm4	# j-1
	movsd	8(%rdi), %xmm5		# k+1
	movsd	-8(%rdi), %xmm6		# k-1

	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7		# 2 * centre

	subsd	%xmm7, %xmm1
	addsd	%xmm2, %xmm1
	mulsd	%xmm8, %xmm1		# 0.125*(i+1 - 2c + i-1)

	subsd	%xmm7, %xmm3
	addsd	%xmm4, %xmm3
	mulsd	%xmm8, %xmm3		# 0.125*(j+1 - 2c + j-1)

	subsd	%xmm7, %xmm5
	addsd	%xmm6, %xmm5
	mulsd	%xmm8, %xmm5		# 0.125*(k+1 - 2c + k-1)

	addsd	%xmm3, %xmm1
	addsd	%xmm5, %xmm1
	addsd	%xmm0, %xmm1

	movsd	%xmm1, (%rsi)

	addq	$8, %rdi
	addq	$8, %rsi
	jmp	.Lk

.Lk_done:
	# advance p_src/p_dst to &.[i][j+1][1]
	addq	$16, %rdi
	addq	$16, %rsi
	incq	%rcx
	jmp	.Lj

.Li_next:
	incq	%rax
	jmp	.Li

.Lpass_ret:
	addq	$32, %rsp
	ret

	.size	heat3d, .-heat3d

	.section .rodata
	.align 8
.Lc125:
	.double 0.125
