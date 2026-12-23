	.text
	.globl mvt
	.type mvt, @function

mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8,	%rbx
	# %r9 = A (caller-saved; safe since we make no calls)

	# Pass 1: x1[i] += sum_j A[i*n+j] * y_1[j]
	movq	$0, %r10
.Lp1:
	cmpq	%r12, %r10
	jge	.Lp1e
	imulq	%r12, %r10, %rax
	leaq	(%r9, %rax, 8), %rax
	xorpd	%xmm0, %xmm0
	movq	$0, %r11
.Lp1i:
	cmpq	%r12, %r11
	jge	.Lp1s
	movsd	(%r15, %r11, 8), %xmm1
	mulsd	(%rax, %r11, 8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%r11
	jmp	.Lp1i
.Lp1s:
	addsd	(%r13, %r10, 8), %xmm0
	movsd	%xmm0, (%r13, %r10, 8)
	incq	%r10
	jmp	.Lp1
.Lp1e:

	# Pass 2: x2[i] += sum_j A[j*n+i] * y_2[j]
	movq	$0, %r10
.Lp2:
	cmpq	%r12, %r10
	jge	.Lp2e
	movsd	(%r14, %r10, 8), %xmm0
	movq	$0, %r11
.Lp2i:
	cmpq	%r12, %r11
	jge	.Lp2s
	imulq	%r12, %r11, %rax
	addq	%r10, %rax
	movsd	(%r9, %rax, 8), %xmm1
	mulsd	(%rbx, %r11, 8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%r11
	jmp	.Lp2i
.Lp2s:
	movsd	%xmm0, (%r14, %r10, 8)
	incq	%r10
	jmp	.Lp2
.Lp2e:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size mvt, .-mvt
