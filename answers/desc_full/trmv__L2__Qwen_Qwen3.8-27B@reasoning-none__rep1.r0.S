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
	movq	%rdi, %rdi		# rdi = n
	movq	%rdi, %r14		# r14 = n (for inner loop bound)
	xorl	%eax, %eax		# i = 0
	# We iterate i from 0 to n-1
	# For each i: y[i] = sum_{j=0..i} L[i*n+j] * x[j]
	# We'll use a simple loop.
	# Let's use i as a 64-bit index.
	movq	$0, %r11		# i = 0
.L_outer:
	cmpq	%r15, %r11		# compare i with n
	je	.L_done
	# y[i] = sum_{j=0..i} L[i*n + j] * x[j]
	movq	%r11, %r14		# r14 = i
	movq	%r11, %rcx		# rcx = i (for inner loop)
	mulq	%r15, %rcx		# rcx = i * n (row offset)
	# Now we need to compute sum for j = 0 to i
	# We'll use x87 or SSE. Let's use SSE with double precision.
	# Sum starts at 0.0
	pxor	%xmm0, %xmm0		# sum = 0.0
	movq	$0, %r10		# j = 0
.L_inner:
	cmpq	%r14, %r10		# compare j with i
	je	.L_store
	# load L[i*n + j]
	movq	%rcx, %r11		# r11 = row offset
	leaq	(%rbx, %r11, 8), %r11	# &L[i*n]
	leaq	(%r11, %r10, 8), %r11	# &L[i*n + j]
	movsd	(%r11), %xmm1		# xmm1 = L[i*n+j]
	# load x[j]
	leaq	(%r12, %r10, 8), %r11
	movsd	(%r11), %xmm2		# xmm2 = x[j]
	mulsd	%xmm2, %xmm1		# xmm1 = L[i*n+j] * x[j]
	addsd	%xmm1, %xmm0		# sum += product
	incl	%r10d		# j++
	jmp	.L_inner
.L_store:
	# store sum to y[i]
	leaq	(%r13, %r11, 8), %r11	# &y[i]
	movsd	%xmm0, (%r11)
	incl	%r11d		# i++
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
