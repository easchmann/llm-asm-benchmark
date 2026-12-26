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
	leaq	(%r9, %rax), %r10	# r10 = &A[i*n]

	# ptrY1 = y_1
	movq	%r15, %r11		# We'll reuse r11 for j, but need i for later. Let's use different regs.
	# Actually, let's be more careful with register allocation.
	# Let me redo the register usage:
	# r12 = n (saved)
	# r13 = x1 (saved)
	# r14 = x2 (saved)
	# r15 = y_1 (saved)
	# r8  = y_2 (caller-saved, can use)
	# r9  = A   (caller-saved, can use)
	# r10 = temp
	# r11 = temp
	# rax, rbx, rcx, rdx, rsi, rdi = temp

	# Let me restart with cleaner register usage

.Lstart:
	movq	$0, %rax			# rax = i

.Lp1_i_loop2:
	cmpq	%r12, %rax
	je	.Lp1_done

	# ptrA_row = A + i*n*8
	movq	%rax, %r10
	imulq	%r12, %r10		# r10 = i * n
	salq	$3, %r10			# r10 = i * n * 8
	leaq	(%r9, %r10), %r11	# r11 = &A[i*n]

	xorpd	%xmm0, %xmm0		# sum = 0.0

	movq	$0, %rcx			# rcx = j
.Lp1_j_loop2:
	cmpq	%r12, %rcx
	je	.Lp1_j_done2

	# xmm1 = A[i*n + j] = *(r11 + j*8)
	# xmm2 = y_1[j] = *(r15 + j*8)
	salq	$3, %rdx
	movq	%rcx, %rdx			# rdx = j
	salq	$3, %rdx			# rdx = j*8

	movsd	(%r11, %rdx), %xmm1
	movsd	(%r15, %rdx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rcx
	jmp	.Lp1_j_loop2
.Lp1_j_done2:

	# x1[i] += sum
	# x1[i] is at r13 + i*8
	salq	$3, %rax			# rax = i*8
	addsd	(%r13, %rax), %xmm0
	movsd	%xmm0, (%r13, %rax)

	incq	%rax
	jmp	.Lp1_i_loop2
.Lp1_done:

	# ===== Part 2 =====
	# x2[i] += sum_{j=0}^{n-1} A[j*n + i] * y_2[j]

	movq	$0, %rax			# rax = i

.Lp2_i_loop2:
	cmpq	%r12, %rax
	je	.Lp2_done

	xorpd	%xmm0, %xmm0		# sum = 0.0

	movq	$0, %rcx			# rcx = j
.Lp2_j_loop2:
	cmpq	%r12, %rcx
	je	.Lp2_j_done2

	# A[j*n + i] offset = (j*n + i) * 8
	# y_2[j] offset = j*8

	movq	%rcx, %r10
	imulq	%r12, %r10		# r10 = j*n
	addq	%rax, %r10		# r10 = j*n + i
	salq	$3, %r10			# r10 = (j*n + i)*8

	salq	$3, %rdx
	movq	%rcx, %rdx			# rdx = j
	salq	$3, %rdx			# rdx = j*8

	movsd	(%r9, %r10), %xmm1	# xmm1 = A[j*n + i]
	movsd	(%r8, %rdx), %xmm2	# xmm2 = y_2[j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rcx
	jmp	.Lp2_j_loop2
.Lp2_j_done2:

	# x2[i] += sum
	# x2[i] is at r14 + i*8
	salq	$3, %rax			# rax = i*8
	addsd	(%r14, %rax), %xmm0
	movsd	%xmm0, (%r14, %rax)

	incq	%rax
	jmp	.Lp2_i_loop2
.Lp2_done:

	# Epilogue
	leave
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size mvt, .-mvt
