	.text
	.globl mvt
	.type mvt, @function

mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rdx, %r14		# r14 = x2
	movq	%rcx, %r15		# r15 = y_1
	movq	%r8,  %rbx		# rbx = y_2
	# r9 = A (caller-saved, no need to save)

	# ===== PASS 1: x1[i] += dot(A[i,:], y_1) =====
	movq	$0, %r10		# i = 0
.Lp1_outer:
	cmpq	%r10, %r12
	jge	.Lp1_done
	movq	%r10, %rax
	imulq	%r12, %rax
	leaq	(%r9, %rax, 8), %rax		# rax = &A[i*n]
	xorpd	%xmm0, %xmm0
	movq	$0, %r11
.Lp1_inner:
	cmpq	%r11, %r12
	jge	.Lp1_store
	movsd	(%r15, %r11, 8), %xmm1
	mulsd	(%rax, %r11, 8), %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %r11
	jmp	.Lp1_inner
.Lp1_store:
	addsd	(%r13, %r10, 8), %xmm0
	movsd	%xmm0, (%r13, %r10, 8)
	addq	$1, %r10
	jmp	.Lp1_outer
.Lp1_done:

	# ===== PASS 2: x2[i] += sum_j A[j*n+i] * y_2[j] =====
	movq	$0, %r10		# i = 0
.Lp2_outer:
	cmpq	%r10, %r12
	jge	.Ldone
	movsd	(%r14, %r10, 8), %xmm0
	movq	$0, %r11
.Lp2_inner:
	cmpq	%r11, %r12
	jge	.Lp2_store
	movq	%r11, %rax
	imulq	%r12, %rax
	addq	%r10, %rax		# rax = j*n + i
	movsd	(%r9, %rax, 8), %xmm1
	mulsd	(%rbx, %r11, 8), %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %r11
	jmp	.Lp2_inner
.Lp2_store:
	movsd	%xmm0, (%r14, %r10, 8)
	addq	$1, %r10
	jmp	.Lp2_outer
.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size mvt, .-mvt
