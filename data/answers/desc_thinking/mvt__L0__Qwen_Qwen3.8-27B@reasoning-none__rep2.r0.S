	.text
	.globl mvt
	.type mvt, @function

mvt:
	# System V AMD64 ABI arguments:
	# %rdi = n
	# %rsi = x1
	# %rdx = x2
	# %rcx = y_1
	# %r8  = y_2
	# %r9  = A

	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp
	andq	$-16, %rsp

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rdx, %r14		# r14 = x2
	movq	%rcx, %r15		# r15 = y_1
	# %r8 = y_2, %r9 = A

	# ===== Part 1 =====
	# x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y_1[j]

	movq	$0, %r11			# r11 = i

.Lp1_i_loop:
	cmpq	%r12, %r11
	je	.Lp1_done

	# ptrA_row = A + i*n*8
	movq	%r11, %rax
	imulq	%r12, %rax		# rax = i * n
	salq	$3, %rax			# rax = i * n * 8
	leaq	(%r9, %rax), %rbx	# rbx = &A[i*n]

	# ptrY1 = y_1
	movq	%r15, %r10		# r10 = y_1 (for inner loop)

	xorpd	%xmm0, %xmm0		# sum = 0.0

	movq	$0, %r10			# r10 = j
.Lp1_j_loop:
	cmpq	%r12, %r10
	je	.Lp1_j_done

	# xmm1 = A[i*n + j] = *(rbx + j*8)
	# xmm2 = y_1[j] = *(r15 + j*8)
	# Compute offsets
	movq	%r10, %rax
	salq	$3, %rax			# rax = j*8

	movsd	(%rbx, %rax), %xmm1
	movsd	(%r15, %rax), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r10
	jmp	.Lp1_j_loop
.Lp1_j_done:

	# x1[i] += sum
	# x1[i] is at r13 + i*8
	movq	%r11, %rax
	salq	$3, %rax			# rax = i*8
	addsd	(%r13, %rax), %xmm0
	movsd	%xmm0, (%r13, %rax)

	incq	%r11
	jmp	.Lp1_i_loop
.Lp1_done:

	# ===== Part 2 =====
	# x2[i] += sum_{j=0}^{n-1} A[j*n + i] * y_2[j]

	movq	$0, %r11			# r11 = i

.Lp2_i_loop:
	cmpq	%r12, %r11
	je	.Lp2_done

	# For fixed i, iterate j: term = A[j*n + i] * y_2[j]
	xorpd	%xmm0, %xmm0		# sum = 0.0

	movq	$0, %r10			# r10 = j
.Lp2_j_loop:
	cmpq	%r12, %r10
	je	.Lp2_j_done

	# A[j*n + i] offset = (j*n + i) * 8
	# y_2[j] offset = j*8

	# Compute (j*n + i) * 8
	movq	%r10, %rax
	imulq	%r12, %rax		# rax = j*n
	addq	%r11, %rax		# rax = j*n + i
	salq	$3, %rax			# rax = (j*n + i)*8

	movq	%r10, %rcx
	salq	$3, %rcx			# rcx = j*8

	movsd	(%r9, %rax), %xmm1	# xmm1 = A[j*n + i]
	movsd	(%r8, %rcx), %xmm2	# xmm2 = y_2[j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r10
	jmp	.Lp2_j_loop
.Lp2_j_done:

	# x2[i] += sum
	# x2[i] is at r14 + i*8
	movq	%r11, %rax
	salq	$3, %rax			# rax = i*8
	addsd	(%r14, %rax), %xmm0
	movsd	%xmm0, (%r14, %rax)

	incq	%r11
	jmp	.Lp2_i_loop
.Lp2_done:

	# Epilogue
	leave
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size mvt, .-mvt
