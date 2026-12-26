	.text
	.globl	atax
	.p2align	4, 0x90
	.type	atax, %function
atax:
	# SysV: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	# We will reorder registers as we go to keep the layout clear:
	# r12 = m, r13 = n, r14 = A, r15 = x, rbx = y
	# r9 = tmp (unchanged)

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12          # r12 = m
	movq	%rsi, %r13          # r13 = n
	movq	%rdx, %r14          # r14 = A
	movq	%rcx, %r15          # r15 = x
	movq	%r8,  %rbx          # rbx = y
	# r9 = tmp (still)

	# Make sure m >= 1, n >= 1 is guaranteed by caller.

	# ========== Part 1: tmp = A * x ==========
	xorl	%edi, %edi          # i = 0

.Lrow_outer:
	testq	%r13, %r13
	jz	.Lrow_skip

	movq	%rdi, %rax
	imulq	%r13, %rax
	leaq	(%r14,%rax,8), %rsi # -> A[i,:]
	movq	%r15, %rdx          # -> x
	movq	%r13, %rax          # rax = n

	pxor	%xmm0, %xmm0
	pxor	%xmm1, %xmm1

	cmpq	$4, %rax
	jb	.Lrow_scalar

.Lrow_unroll:
	movupd	(%rsi), %xmm2
	movupd	(%rdx), %xmm3
	mulpd	%xmm3, %xmm2
	addpd	%xmm2, %xmm0

	movupd	16(%rsi), %xmm2
	movupd	16(%rdx), %xmm3
	mulpd	%xmm3, %xmm2
	addpd	%xmm2, %xmm1

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lrow_unroll

.Lrow_scalar:
	testq	%rax, %rax
	jz	.Lrow_reduce

.Lrow_scalar_loop:
	movsd	(%rsi), %xmm2
	movsd	(%rdx), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rax
	jnz	.Lrow_scalar_loop

.Lrow_reduce:
	addpd	%xmm1, %xmm0
	movapd	%xmm0, %xmm1
	unpckhpd %xmm0, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r9,%rdi,8)
	jmp	.Lrow_inc

.Lrow_skip:
	pxor	%xmm0, %xmm0
	movsd	%xmm0, (%r9,%rdi,8)

.Lrow_inc:
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lrow_outer

	# ========== Part 2: y = A^T * tmp ==========
	# Zero y first
	movq	%rbx, %rdi
	movq	%r13, %rcx
	pxor	%xmm0, %xmm0

	cmpq	$4, %rcx
	jb	.Lzero_tail

.Lzero_loop:
	movups	%xmm0, (%rdi)
	movups	%xmm0, 16(%rdi)
	addq	$32, %rdi
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lzero_loop

.Lzero_tail:
	testq	%rcx, %rcx
	jz	.Lacc_begin
.Lzero_scalar:
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jnz	.Lzero_scalar

.Lacc_begin:
	xorl	%edi, %edi

.Lacc_outer:
	testq	%r13, %r13
	jz	.Lacc_next

	movq	%rdi, %rax
	imulq	%r13, %rax
	leaq	(%r14,%rax,8), %rsi # -> A[i,:]
	movsd	(%r9,%rdi,8), %xmm0 # tmp[i]
	unpcklpd %xmm0, %xmm0      # broadcast to both lanes

	movq	%rbx, %rdx          # -> y
	movq	%r13, %rcx

	cmpq	$4, %rcx
	jb	.Lacc_scalar

.Lacc_unroll:
	movupd	(%rsi), %xmm1
	movupd	(%rdx), %xmm2
	mulpd	%xmm0, %xmm1
	addpd	%xmm1, %xmm2
	movupd	%xmm2, (%rdx)

	movupd	16(%rsi), %xmm1
	movupd	16(%rdx), %xmm2
	mulpd	%xmm0, %xmm1
	addpd	%xmm1, %xmm2
	movupd	%xmm2, 16(%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lacc_unroll

.Lacc_scalar:
	testq	%rcx, %rcx
	jz	.Lacc_next

.Lacc_scalar_loop:
	movsd	(%rsi), %xmm1
	movsd	(%rdx), %xmm2
	mulsd	%xmm0, %xmm1
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lacc_scalar_loop

.Lacc_next:
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lacc_outer

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	atax, .-atax
