	.file	"atax.s"
	.text
	.globl atax
	.type atax, @function

atax:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10

	# Args: m=%rdi, n=%rsi, A=%rdx, x=%rcx, y=%r8, tmp=%r9
	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A base
	movq	%rcx, %r15		# x base
	movq	%r9,  %rbx		# tmp base
	# %r8 = y base

	# ========== Phase 1: tmp = A * x ==========
	movq	%r14, %rax		# rax = current row start in A
	movq	%rbx, %rdx		# rdx = tmp write pointer
	movq	%r12, %r11		# r11 = m (row counter)

.Lp1_row:
	testq	%r11, %r11
	je	.Lp1_done

	xorps	%xmm0, %xmm0	# SIMD accumulator
	xorps	%xmm1, %xmm1	# Scalar accumulator

	movq	%rax, %rsi		# rsi = row data pointer
	movq	%r15, %rcx		# rcx = x pointer
	movq	%r13, %r10		# r10 = n/2 iterations
	shrq	$1, %r10

.Lp1_vec:
	testq	%r10, %r10
	je	.Lp1_tail
	movupd	(%rsi), %xmm2
	movupd	(%rcx), %xmm3
	mulpd	%xmm3, %xmm2
	addpd	%xmm2, %xmm0
	addq	$16, %rsi
	addq	$16, %rcx
	decq	%r10
	jmp	.Lp1_vec

.Lp1_tail:
	testq	$1, %r13
	jne	.Lp1_tail_do
	jmp	.Lp1_hsum

.Lp1_tail_do:
	movsd	(%rsi), %xmm2
	movsd	(%rcx), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	jmp	.Lp1_hsum

.Lp1_hsum:
	movhlps	%xmm0, %xmm2	# xmm2 low = high double of xmm0
	addsd	%xmm2, %xmm0	# xmm0 low = sum of both doubles
	addsd	%xmm1, %xmm0	# add scalar tail
	movsd	%xmm0, (%rdx)	# store to tmp[i]

	addq	$8, %rdx
	leaq	(%rax, %r13, 8), %rax	# advance to next row
	decq	%r11
	jmp	.Lp1_row

.Lp1_done:

	# ========== Phase 2: y = A^T * tmp ==========
	# Zero out y
	movq	%r8, %rax
	movq	%r13, %r10		# r10 = n/2
	shrq	$1, %r10
	pxor	%xmm0, %xmm0

.Lp2_zero_vec:
	testq	%r10, %r10
	je	.Lp2_zero_tail
	movupd	%xmm0, (%rax)
	addq	$16, %rax
	decq	%r10
	jmp	.Lp2_zero_vec

.Lp2_zero_tail:
	testq	$1, %r13
	jne	.Lp2_zero_do
	jmp	.Lp2_zero_done

.Lp2_zero_do:
	movq	%xmm0, (%rax)	# store 8 bytes of zero
.Lp2_zero_done:

	# For each row i: y[j] += A[i*n+j] * tmp[i]
	movq	%r14, %rax		# rax = A row pointer
	movq	%rbx, %rdx		# rdx = tmp pointer
	movq	%r12, %r11		# r11 = m

.Lp2_row:
	testq	%r11, %r11
	je	.Lp2_done

	movsd	(%rdx), %xmm1
	unpcklpd	%xmm1, %xmm1	# xmm1 = [t, t]

	movq	%rax, %rsi		# row data pointer
	movq	%r8, %rcx		# y pointer
	movq	%r13, %r10		# n/2 pairs
	shrq	$1, %r10

.Lp2_vec:
	testq	%r10, %r10
	je	.Lp2_tail
	movupd	(%rsi), %xmm2
	mulpd	%xmm1, %xmm2
	movupd	(%rcx), %xmm3
	addpd	%xmm2, %xmm3
	movupd	%xmm3, (%rcx)
	addq	$16, %rsi
	addq	$16, %rcx
	decq	%r10
	jmp	.Lp2_vec

.Lp2_tail:
	testq	$1, %r13
	jne	.Lp2_tail_do
	jmp	.Lp2_row_done

.Lp2_tail_do:
	movsd	(%rsi), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	(%rcx), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%rcx)

.Lp2_row_done:
	addq	$8, %rdx
	leaq	(%rax, %r13, 8), %rax
	decq	%r11
	jmp	.Lp2_row

.Lp2_done:
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
