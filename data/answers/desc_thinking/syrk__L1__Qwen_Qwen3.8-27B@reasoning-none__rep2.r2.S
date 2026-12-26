	.text
	.globl syrk
	.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta, %rdx = C, %rcx = A

syrk:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	subq	$96, %rsp

	# Save xmm6-11 to stack (6 x 16 = 96 bytes)
	movups	%xmm6, 0(%rsp)
	movups	%xmm7, 16(%rsp)
	movups	%xmm8, 32(%rsp)
	movups	%xmm9, 48(%rsp)
	movups	%xmm10, 64(%rsp)
	movups	%xmm11, 80(%rsp)

	# Save arguments
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = m
	movq	%rdx, %r14		# r14 = C
	movq	%rcx, %r15		# r15 = A
	movups	%xmm0, 96(%rsp)  # save alpha
	movups	%xmm1, 112(%rsp)  # save beta

	testq	%r12, %r12
	je	.Lfinish

	movq	$0, %r8		# r8 = i

.Lloop_i:
	# r8 = i
	# &A[i] = A + i*m*8
	movq	%r8, %rax
	imulq	%r13, %rax
	shlq	$3, %rax
	addq	%r15, %rax
	movq	%rax, %r9		# r9 = &A[i][0]

	# &C[i] = C + i*n*8
	movq	%r8, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	addq	%r14, %rax
	movq	%rax, %r10		# r10 = &C[i][0]

	movq	$0, %rax		# rax = j
	movq	%r8, %r11		# r11 = i (limit)

.Lloop_j:
	# rax = j, r11 = i, r9 = &A[i], r10 = &C[i]
	# &A[j] = A + j*m*8
	movq	%rax, %rbx
	imulq	%r13, %rbx
	shlq	$3, %rbx
	addq	%r15, %rbx		# rbx = &A[j][0]

	# Save j for later
	pushq	%rax		# push j

	# Compute dot product of A[i] and A[j]
	# r9 = &A[i], rbx = &A[j]
	movq	%r9, %rax		# rax = ptr to A[i]
	movq	%rbx, %rbx		# rbx = ptr to A[j]
	movq	%r13, %rcx		# rcx = m

	# Initialize accumulators
	pxor	%xmm0, %xmm0
	pxor	%xmm1, %xmm1

.Ldot_loop:
	cmpq	$0, %rcx
	je	.Ldot_done

	# Process 2 doubles at a time if possible
	# For simplicity, do one double at a time
	movsd	(%rax), %xmm2
	movsd	(%rbx), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0
	addq	$8, %rax
	addq	$8, %rbx
	decq	%rcx
	jmp	.Ldot_loop

.Ldot_done:
	# xmm0 = dot product
	# C[i][j] = beta * C[i][j] + alpha * dot
	# &C[i][j] = r10 + j*8
	# j was pushed, but we need it. Let's pop it.
	popq	%rax		# rax = j

	movq	%rax, %rbx
	shlq	$3, %rbx
	addq	%r10, %rbx		# rbx = &C[i][j]

	# Load alpha and beta
	movups	96(%rsp), %xmm2   # alpha
	movups	112(%rsp), %xmm3  # beta

	# C[i][j] = beta * C[i][j] + alpha * dot
	movsd	(%rbx), %xmm4
	mulsd	%xmm3, %xmm4
	mulsd	%xmm2, %xmm0	# xmm0 = alpha * dot
	addsd	%xmm0, %xmm4
	movsd	%xmm4, (%rbx)

	# Next j
	movq	%rax, %rax
	incl	%rax
	cmpq	%r11, %rax
	jle	.Lloop_j

	# Next i
	incl	%r8
	cmpq	%r12, %r8
	jl	.Lloop_i

.Lfinish:
	movups	0(%rsp), %xmm6
	movups	16(%rsp), %xmm7
	movups	32(%rsp), %xmm8
	movups	48(%rsp), %xmm9
	movups	64(%rsp), %xmm10
	movups	80(%rsp), %xmm11
	movups	96(%rsp), %xmm0
	movups	112(%rsp), %xmm1
	addq	$96, %rsp
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
