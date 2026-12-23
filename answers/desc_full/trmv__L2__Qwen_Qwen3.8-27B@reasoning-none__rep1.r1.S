	.file	"trmv.s"
	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	pushq	%r10
	pushq	%r11
	movq	%rdi, %r15		# n
	movq	%rsi, %rbx		# L
	movq	%rdx, %r12		# x
	movq	%rcx, %r13		# y
	xorl	%r11d, %r11d	# i = 0
.L_outer:
	cmpq	%r15, %r11
	je	.L_done
	# Compute row offset for L[i]
	# r14 = i * n
	movq	%r11, %r14
	imulq	%r15, %r14
	# Inner loop: j = 0 to i
	pxor	%xmm0, %xmm0		# sum = 0.0
	xorl	%r10d, %r10d		# j = 0
.L_inner:
	cmpq	%r11, %r10
	je	.L_store
	# L[i*n + j]
	leaq	(%rbx, %r14, 8), %r11
	leaq	(%r11, %r10, 8), %r11
	movsd	(%r11), %xmm1
	# x[j]
	leaq	(%r12, %r10, 8), %r11
	movsd	(%r11), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	incl	%r10d
	jmp	.L_inner
.L_store:
	leaq	(%r13, %r11, 8), %r11
	movsd	%xmm0, (%r11)
	incl	%r11d
	jmp	.L_outer
.L_done:
	popq	%r11
	popq	%r10
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret
	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
