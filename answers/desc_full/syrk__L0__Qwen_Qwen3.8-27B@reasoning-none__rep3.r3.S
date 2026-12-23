	.text
	.globl syrk
	.type syrk, @function
syrk:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	pushq	%rbp
	pushq	%rbx
	subq	$8, %rsp
	andq	$-32, %rsp

	# n = %rdi, m = %rsi, alpha = %xmm0, beta = %xmm1
	# C = %rdx, A = %rcx
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# m
	movq	%rdx, %r14		# C
	movq	%rcx, %r15		# A
	movapd	%xmm0, %xmm2		# save alpha
	movapd	%xmm1, %xmm3		# save beta

	# Phase 1: Scale C[i*n+j] *= beta for j <= i
	movq	$0, %rbx			# i
.Lscale_i:
	cmpq	%r12, %rbx
	je	.Lphase2

	# rbp = &C[i*n]
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r14, %rax, 8), %rbp

	# Scale i+1 elements (j=0 to i)
	movq	%rbx, %r10		# count = i, we process j=0..i so count is i+1
	incq	%r10
	cmpq	$0, %r10
	jle	.Lnext_scale_i

	movq	$0, %r11		# j
.Lscale_j:
	cmpq	%r11, %r10
	je	.Lnext_scale_i
	movsd	0(%rbp), %xmm0
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, 0(%rbp)
	addq	$8, %rbp
	addq	$1, %r11
	jmp	.Lscale_j

.Lnext_scale_i:
	addq	$1, %rbx
	jmp	.Lscale_i

.Lphase2:
	# Phase 2: C[i*n+j] += alpha * A[i*m+k] * A[j*m+k] for j <= i, all k
	movq	$0, %rbx			# i
.Louter_i:
	cmpq	%r12, %rbx
	je	.Ldone

	# rbp = &C[i*n]
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r14, %rax, 8), %rbp

	# k loop
	movq	$0, %r11		# k
.Louter_k:
	cmpq	%r13, %r11
	je	.Lnext_i

	# Load A[i*m+k] and multiply by alpha
	movq	%rbx, %rax
	imulq	%r13, %rax
	addq	%r11, %rax
	salq	$3, %rax
	leaq	(%r15, %rax), %r10
	movsd	0(%r10), %xmm0
	mulsd	%xmm2, %xmm0		# xmm0 = alpha * A[i*m+k]

	# j loop: j = 0 to i (inclusive)
	cmpq	$0, %rbx
	jl	.Lnext_k		# if i < 0 (shouldn't happen), skip

	movq	%rbx, %r10		# count = i, we process j=0..i so count is i+1
	incq	%r10
	movq	$0, %r8		# j
	movq	%rbp, %r9		# save &C[i*n]
.Linner_j:
	cmpq	%r8, %r10
	je	.Lnext_k

	# Load A[j*m+k]
	movq	%r8, %rax
	imulq	%r13, %rax
	addq	%r11, %rax
	salq	$3, %rax
	leaq	(%r15, %rax), %r10
	movsd	0(%r10), %xmm1
	mulsd	%xmm0, %xmm1		# xmm1 = (alpha*A[i*m+k]) * A[j*m+k]

	# Add to C[i*n+j]
	movq	%r8, %rax
	salq	$3, %rax
	leaq	(%r9, %rax), %r10
	movsd	0(%r10), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, 0(%r10)

	addq	$1, %r8
	jmp	.Linner_j

.Lnext_k:
	addq	$1, %r11
	jmp	.Louter_k

.Lnext_i:
	addq	$1, %rbx
	jmp	.Louter_i

.Ldone:
	addq	$8, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
	.size syrk, .-syrk
