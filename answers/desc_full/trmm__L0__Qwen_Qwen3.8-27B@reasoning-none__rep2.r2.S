	.text
	.globl trmm
	.type trmm, @function
trmm:
	# void trmm(long m, long n, double alpha, const double *A, double *B)
	# System V calling convention:
	#   rdi = m
	#   rsi = n
	#   xmm0 = alpha (as double, in register per the spec)
	#   rdx = A
	#   r8  = B

	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movsd	%xmm0, %xmm1	# xmm1 = alpha (save since we'll use xmm0)
	movq	%rdx, %r14		# r14 = A
	movq	%r8, %rbx		# rbx = B

	# i = 0
	movq	$0, %rbp

.Li_loop:
	cmpq	%r12, %rbp
	jge	.Lend

	# j = 0
	movq	$0, %r15

.Lj_loop:
	cmpq	%r13, %r15
	jge	.Lnext_i

	# temp = B[i*n + j]
	# offset = (i*n + j) * 8
	movq	%rbp, %rax
	imulq	%r13, %rax
	addq	%r15, %rax
	shlq	$3, %rax
	lea	(%rbx, %rax), %rax
	movsd	(%rax), %xmm0	# xmm0 = B[i*n+j]

	# Save the address of B[i*n+j] for later store
	movq	%rax, %r8

	# k = i + 1
	movq	%rbp, %rdi
	incq	%rdi	# k = i + 1

.Lk_loop:
	cmpq	%r12, %rdi
	jge	.Lk_done

	# a = A[k*m + i] = A[rdi * r12 + rbp]
	# offset = (rdi * r12 + rbp) * 8
	movq	%rdi, %rax
	imulq	%r12, %rax
	addq	%rbp, %rax
	shlq	$3, %rax
	lea	(%r14, %rax), %rax
	movsd	(%rax), %xmm2	# xmm2 = A[k*m+i]

	# b = B[k*n + j] = B[rdi * r13 + r15]
	# offset = (rdi * r13 + r15) * 8
	movq	%rdi, %rax
	imulq	%r13, %rax
	addq	%r15, %rax
	shlq	$3, %rax
	lea	(%rbx, %rax), %rax
	movsd	(%rax), %xmm3	# xmm3 = B[k*n+j]

	# temp += a * b
	mulsd	%xmm3, %xmm2	# xmm2 = a * b
	addsd	%xmm2, %xmm0	# xmm0 += a * b

	incq	%rdi
	jmp	.Lk_loop

.Lk_done:
	# B[i*n+j] = alpha * temp
	mulsd	%xmm1, %xmm0	# xmm0 = alpha * temp

	# Store back to B[i*n+j]
	movsd	%xmm0, (%r8)

	# Next j
	incq	%r15
	jmp	.Lj_loop

.Lnext_i:
	incq	%rbp
	jmp	.Li_loop

.Lend:
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbp
	popl	%rbx
	ret

	.size trmm, .-trmm
	.section .note.GNU-stack,"",@progbits
