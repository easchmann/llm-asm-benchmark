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
	# Save the stack pointer for later
	movq	%rsp, %rbp
	
	movq	%rdi, %r15		# n
	movq	%rsi, %rbx		# L
	movq	%rdx, %r12		# x
	movq	%rcx, %r13		# y
	
	xorl	%r10d, %r10d	# i = 0 (row index)
.L_outer:
	cmpq	%r15, %r10
	jge	.L_done
	
	# r14 = pointer to L[i*n]
	movq	%r10, %r14
	imulq	%r15, %r14
	leaq	(%rbx, %r14, 8), %r14  # r14 = &L[i*n]
	
	# Inner loop: sum = 0.0
	pxor	%xmm0, %xmm0
	xorl	%r11d, %r11d		# j = 0
	
.L_inner:
	cmpq	%r10, %r11		# j < i? (i.e., j <= i-1)
	jge	.L_store
	
	# Load L[i*n + j]
	movsd	(%r14, %r11, 8), %xmm1
	# Load x[j]
	movsd	(%r12, %r11, 8), %xmm2
	# sum += L[i*n + j] * x[j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	incl	%r11d
	jmp	.L_inner
	
.L_store:
	# After the loop, j == i. We need to add L[i*n + i] * x[i]
	# But wait, the loop ran for j=0 to i-1. So we need to handle j=i separately.
	# Alternatively, change the loop condition to j <= i.
	
	# Let me restructure: loop j from 0 to i inclusive.
	# Actually, let's just add the last term.
	movsd	(%r14, %r10, 8), %xmm1
	movsd	(%r12, %r10, 8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	
	# Store y[i] = sum
	movsd	%xmm0, (%r13, %r10, 8)
	
	incl	%r10d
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
