	.text
	.globl cholesky
	.type cholesky, @function

cholesky:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12      # r12 = n
	movq	%rsi, %r13      # r13 = A

	cmpq	$0, %r12
	je	.Lreturn_zero

	movq	$0, %r14        # j = 0

.Louter:
	cmpq	%r12, %r14
	jge	.Lreturn_zero

	# rbp = j * n
	movq	%r14, %rax
	imulq	%r12, %rax
	movq	%rax, %rbp      # rbp = j*n

	# Compute diagonal: diag = A[j][j] - sum_{k=0}^{j-1} A[j*n+k]^2
	# A[j][j] address = r13 + rbp + r14
	leaq	(%r13, %rbp), %rcx
	addq	%r14, %rcx
	movsd	(%rcx), %xmm0   # xmm0 = A[j][j]

	movq	$0, %rax         # k = 0
.Ldiag_k:
	cmpq	%r14, %rax
	jge	.Ldiag_k_done
	# Load L[j][k] at r13 + rbp + rax
	leaq	(%r13, %rbp), %rcx
	addq	%rax, %rcx
	movsd	(%rcx), %xmm1
	mulsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	incq	%rax
	jmp	.Ldiag_k
.Ldiag_k_done:

	# Check if xmm0 <= 0 or NaN
	# Compare with 0.0
	movapd	.Lzero_dp(%rip), %xmm1
	ucomisd	%xmm1, %xmm0
	# If unordered (NaN) or xmm0 <= 0, fail
	jbe	.Lfail_return     # CF=1 or ZF=1 means xmm0 < 0 or xmm0 == 0, or unordered
	jnp	.Ldiag_store
	# PF=0 means unordered (NaN), so fail
.Lfail_return:
	movq	%r14, %rax
	incq	%rax
	jmp	.Lend

.Ldiag_store:
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%rcx)    # Store A[j][j] = sqrt(diag)
	# xmm0 still holds the sqrt value

	# Now process rows i = j+1 to n-1
	movq	%r14, %rax
	incq	%rax              # rax = i = j+1

.Lrow_loop:
	cmpq	%r12, %rax
	jge	.Lnext_col

	# r15 = i * n
	movq	%rax, %rcx
	imulq	%r12, %rcx
	movq	%rcx, %r15      # r15 = i*n

	# Load A[i][j] at r13 + r15 + r14
	leaq	(%r13, %r15), %rcx
	addq	%r14, %rcx
	movsd	(%rcx), %xmm1   # xmm1 = A[i][j]

	# Subtract sum_{k=0}^{j-1} L[i][k] * L[j][k]
	movq	$0, %rdx         # k = 0
.Lk_loop:
	cmpq	%r14, %rdx
	jge	.Lk_done
	# L[i][k] at r13 + r15 + rdx
	leaq	(%r13, %r15), %rcx
	addq	%rdx, %rcx
	movsd	(%rcx), %xmm2
	# L[j][k] at r13 + rbp + rdx
	leaq	(%r13, %rbp), %rcx
	addq	%rdx, %rcx
	movsd	(%rcx), %xmm3
	mulsd	%xmm3, %xmm2
	subsd	%xmm2, %xmm1
	incq	%rdx
	jmp	.Lk_loop
.Lk_done:

	# A[i][j] = xmm1 / xmm0
	divsd	%xmm0, %xmm1
	# Store back
	leaq	(%r13, %r15), %rcx
	addq	%r14, %rcx
	movsd	%xmm1, (%rcx)

	incq	%rax
	jmp	.Lrow_loop

.Lnext_col:
	incq	%r14
	jmp	.Louter

.Lreturn_zero:
	xorq	%rax, %rax

.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.align 4
.Lzero_dp:
	.long	0
	.long	0

	.size cholesky, .-cholesky
