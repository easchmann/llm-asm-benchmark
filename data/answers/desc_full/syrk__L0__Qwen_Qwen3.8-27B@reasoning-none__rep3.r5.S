	.text
	.globl syrk
	.type syrk, @function
syrk:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10

	# Align stack to 16 bytes
	andq	$-16, %rsp

	# Parameters:
	# %rdi = n
	# %rsi = m
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rdx = C
	# %rcx = A

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# m
	movq	%rdx, %r14		# C
	movq	%rcx, %r15		# A

	# Save alpha and beta
	movapd	%xmm0, %xmm2		# xmm2 = alpha
	movapd	%xmm1, %xmm3		# xmm3 = beta

	# Phase 1: Scale C[i*n+j] *= beta for j=0..i
	movq	$0, %rbx			# i
.Lscale_i:
	cmpq	%r12, %rbx
	jge	.Lphase2

	# rbp = &C[i*n]
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r14, %rax, 8), %rbp

	# count = i + 1
	movq	%rbx, %r10
	incq	%r10

	# j = 0
	movq	$0, %r11
.Lscale_j:
	cmpq	%r10, %r11
	jge	.Lnext_scale_i
	# C[i*n + j] *= beta
	movsd	(%rbp), %xmm0
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, (%rbp)
	addq	$8, %rbp
	addq	$1, %r11
	jmp	.Lscale_j

.Lnext_scale_i:
	addq	$1, %rbx
	jmp	.Lscale_i

	# Phase 2: Add alpha * A[i*m+k] * A[j*m+k] to C[i*n+j]
.Lphase2:
	movq	$0, %rbx			# i
.Louter_i:
	cmpq	%r12, %rbx
	jge	.Ldone

	# rbp = &C[i*n]
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r14, %rax, 8), %rbp

	# k = 0
	movq	$0, %r11		# k
.Louter_k:
	cmpq	%r13, %r11
	jge	.Lnext_i

	# Compute A[i*m + k]
	movq	%rbx, %rax
	imulq	%r13, %rax
	addq	%r11, %rax
	salq	$3, %rax
	leaq	(%r15, %rax), %r10

	# Load A[i*m+k] and multiply by alpha
	movsd	(%r10), %xmm0
	mulsd	%xmm2, %xmm0		# xmm0 = alpha * A[i*m+k]

	# j loop: j = 0 to i (inclusive)
	movq	$0, %r10		# j
.Linner_j:
	cmpq	%rbx, %r10
	jg	.Lnext_k

	# Compute A[j*m + k]
	movq	%r10, %rax
	imulq	%r13, %rax
	addq	%r11, %rax
	salq	$3, %rax
	leaq	(%r15, %rax), %r10

	# Load A[j*m+k]
	movsd	(%r10), %xmm1
	mulsd	%xmm0, %xmm1		# xmm1 = (alpha*A[i*m+k]) * A[j*m+k]

	# Add to C[i*n + j]
	movq	%r10, %rax
	salq	$3, %rax
	leaq	(%rbp, %rax), %r10
	movsd	(%r10), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%r10)

	addq	$1, %r10
	jmp	.Linner_j

.Lnext_k:
	addq	$1, %r11
	jmp	.Louter_k

.Lnext_i:
	addq	$1, %rbx
	jmp	.Louter_i

.Ldone:
	# Restore stack and registers
	addq	$8, %rsp		# Re-align (we pushed 8 qwords, but need to restore alignment)
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size syrk, .-syrk
