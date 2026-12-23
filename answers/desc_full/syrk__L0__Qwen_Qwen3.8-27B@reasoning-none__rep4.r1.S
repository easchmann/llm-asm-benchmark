	.text
	.globl syrk
	.type syrk, @function

syrk:
	# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
	#
	# System V x86-64:
	#   %rdi = n
	#   %rsi = m
	#   %xmm0 = alpha
	#   %xmm1 = beta
	#   %rdx = C
	#   %rcx = A

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		# n
	movq	%rsi, %r13		# m
	movq	%rdx, %r12		# C pointer
	movq	%rcx, %rbx		# A pointer
	movapd	%xmm0, %xmm6		# alpha
	movapd	%xmm1, %xmm7		# beta

	movq	$0, %r11		# i = 0

.LL_syrk_i:
	cmpq	%r14, %r11		# if i >= n, exit
	jge	.LL_syrk_done

	# Compute row pointers
	# C row i: C + i*n*8
	movq	%r14, %rax
	imulq	%r11, %rax		# rax = i * n
	shlq	$3, %rax		# multiply by 8
	leaq	(%r12, %rax), %rax	# %rax = &C[i][0]

	# A row i: A + i*m*8
	movq	%r13, %rcx
	imulq	%r11, %rcx		# rcx = i * m
	shlq	$3, %rcx		# multiply by 8
	leaq	(%rbx, %rcx), %rcx	# %rcx = &A[i][0]

	# Step 1: Multiply C[i][0..i] by beta
	movq	$0, %r10		# j = 0

.LL_syrk_beta:
	cmpq	%r11, %r10		# if j > i, exit
	jg	.LL_syrk_beta_done

	# C[i][j] is at C + (i*n + j)*8
	# We have &C[i][0] in %rax, so C[i][j] is at %rax + j*8
	leaq	(%rax, %r10, 8), %rdi	# %rdi = &C[i][j]

	movapd	(%rdi), %xmm0		# xmm0 = C[i][j]
	mulpd	%xmm7, %xmm0		# xmm0 = C[i][j] * beta
	movapd	%xmm0, (%rdi)		# store back

	incq	%r10
	jmp	.LL_syrk_beta

.LL_syrk_beta_done:

	# Step 2: For k = 0 to m-1:
	#   val = A[i][k]
	#   For j = 0 to i:
	#     C[i][j] += alpha * val * A[j][k]
	movq	$0, %r10		# k = 0

.LL_syrk_k:
	cmpq	%r13, %r10		# if k >= m, exit
	jge	.LL_syrk_k_done

	# A[i][k] is at A + (i*m + k)*8
	# We have &A[i][0] in %rcx, so A[i][k] is at %rcx + k*8
	leaq	(%rcx, %r10, 8), %r8	# %r8 = &A[i][k]
	movlpd	(%r8), %xmm0		# xmm0 = A[i][k]

	# Compute alpha * A[i][k]
	mulpd	%xmm6, %xmm0		# xmm0 = alpha * A[i][k]

	# Now for j = 0 to i:
	#   C[i][j] += (alpha * A[i][k]) * A[j][k]
	movq	$0, %r9		# j = 0

.LL_syrk_j:
	cmpq	%r11, %r9		# if j > i, exit
	jg	.LL_syrk_j_done

	# A[j][k] is at A + (j*m + k)*8
	movq	%r13, %rax
	imulq	%r9, %rax		# rax = j * m
	addq	%r10, %rax		# rax = j*m + k
	shlq	$3, %rax		# multiply by 8
	leaq	(%rbx, %rax), %rax	# %rax = &A[j][k]
	movlpd	(%rax), %xmm1		# xmm1 = A[j][k]

	# Compute (alpha * A[i][k]) * A[j][k]
	mulpd	%xmm0, %xmm1		# xmm1 = alpha * A[i][k] * A[j][k]

	# C[i][j] is at C + (i*n + j)*8
	# We have &C[i][0] in %rax? No, %rax was overwritten. Let me recompute.
	# Actually, we need to reload &C[i][0] or keep it. Let me restructure.
	# For now, recompute:
	movq	%r14, %rax
	imulq	%r11, %rax		# rax = i * n
	addq	%r9, %rax		# rax = i*n + j
	shlq	$3, %rax		# multiply by 8
	leaq	(%r12, %rax), %rax	# %rax = &C[i][j]

	movlpd	(%rax), %xmm2		# xmm2 = C[i][j]
	addpd	%xmm1, %xmm2		# xmm2 = C[i][j] + product
	movlpd	%xmm2, (%rax)		# store back

	incq	%r9
	jmp	.LL_syrk_j

.LL_syrk_j_done:

	incq	%r10
	jmp	.LL_syrk_k

.LL_syrk_k_done:

	# Increment i
	incq	%r11
	jmp	.LL_syrk_i

.LL_syrk_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
