	.file	"jacobi2d.s"
	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
	.section	.rodata
.LC_0_2:
	.quad	0x3fc999999999999a	# 0.2

	.text
jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	# Setup
	movq	%rdi, %r15		# tsteps
	movq	%rsi, %r14		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# B

	# Load constant 0.2 into %xmm5
	movsd	.LC_0_2(%rip), %xmm5

	# row stride = n * 8
	movq	%r14, %r10
	shlq	$3, %r10

.Lstep_loop:
	# Pass 1: B from A
	movq	%r12, %r8		# src = A
	movq	%r13, %r9		# dest = B

	movq	$1, %r11		# i = 1
.Lrow1:
	cmpq	%r14, %r11
	jge	.Lpass1_done

	movq	$1, %r8		# j = 1
.Lcol1:
	cmpq	%r14, %r8
	jge	.Lnext_row1

	# Compute idx = i*n + j, then idx*8
	movq	%r11, %rax
	imulq	%r14, %rax
	addq	%r8, %rax
	shlq	$3, %rax

	# center
	lea	(%r12,%rax), %rax
	movsd	(%rax), %xmm0

	# up
	subq	%r10, %rax
	movsd	(%rax), %xmm1

	# down: recompute center offset
	movq	%r11, %rax
	imulq	%r14, %rax
	addq	%r8, %rax
	shlq	$3, %rax
	addq	%r10, %rax
	lea	(%r12,%rax), %rax
	movsd	(%rax), %xmm2

	# left
	movq	%r11, %rax
	imulq	%r14, %rax
	addq	%r8, %rax
	decq	%rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rax
	movsd	(%rax), %xmm3

	# right
	movq	%r11, %rax
	imulq	%r14, %rax
	addq	%r8, %rax
	incq	%rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rax
	movsd	(%rax), %xmm4

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	mulsd	%xmm5, %xmm0

	# Store to dest
	movq	%r11, %rax
	imulq	%r14, %rax
	addq	%r8, %rax
	shlq	$3, %rax
	lea	(%r9,%rax), %rax
	movsd	%xmm0, (%rax)

	addq	$1, %r8
	jmp	.Lcol1

.Lnext_row1:
	addq	$1, %r11
	jmp	.Lrow1

.Lpass1_done:
	xchgq	%r12, %r13

	# Pass 2: A from B
	movq	%r13, %r8		# src = B (now in r13 after swap, but we use r12 as src)
	# After xchg, r12 = B, r13 = A
	movq	%r12, %r8		# src = B
	movq	%r13, %r9		# dest = A

	movq	$1, %r11		# i = 1
.Lrow2:
	cmpq	%r14, %r11
	jge	.Lpass2_done

	movq	$1, %r8		# j = 1
.Lcol2:
	cmpq	%r14, %r8
	jge	.Lnext_row2

	# Compute idx = i*n + j, then idx*8
	movq	%r11, %rax
	imulq	%r14, %rax
	addq	%r8, %rax
	shlq	$3, %rax

	# center
	lea	(%r12,%rax), %rax
	movsd	(%rax), %xmm0

	# up
	subq	%r10, %rax
	movsd	(%rax), %xmm1

	# down
	movq	%r11, %rax
	imulq	%r14, %rax
	addq	%r8, %rax
	shlq	$3, %rax
	addq	%r10, %rax
	lea	(%r12,%rax), %rax
	movsd	(%rax), %xmm2

	# left
	movq	%r11, %rax
	imulq	%r14, %rax
	addq	%r8, %rax
	decq	%rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rax
	movsd	(%rax), %xmm3

	# right
	movq	%r11, %rax
	imulq	%r14, %rax
	addq	%r8, %rax
	incq	%rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rax
	movsd	(%rax), %xmm4

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	mulsd	%xmm5, %xmm0

	# Store to dest
	movq	%r11, %rax
	imulq	%r14, %rax
	addq	%r8, %rax
	shlq	$3, %rax
	lea	(%r9,%rax), %rax
	movsd	%xmm0, (%rax)

	addq	$1, %r8
	jmp	.Lcol2

.Lnext_row2:
	addq	$1, %r11
	jmp	.Lrow2

.Lpass2_done:
	xchgq	%r12, %r13

	decq	%r15
	jg	.Lstep_loop

	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	jacobi2d, .-jacobi2d
	.ident	"GCC: (Ubuntu) 9.4.0"
