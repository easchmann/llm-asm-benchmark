	.text
	.globl cholesky
	.type cholesky, @function

cholesky:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	pushq	%rbx

	# r15 = n, r14 = A
	movq	%rdi, %r15
	movq	%rsi, %r14

	movq	$0, %r12			# r12 = j

.L_j_loop:
	cmpq	%r15, %r12
	jge	.L_done

	movq	%r12, %r13			# r13 = j
	# r11 = j * n
	movq	%r13, %r11
	imulq	%r15, %r11

	# d = A[j*n + j]
	lea	(%r14, %r11, 1), %rbx		# rbx = A + j*n
	movsd	(%rbx, %r13, 8), %xmm0	# xmm0 = d

	# Inner loop: k = 0 to j-1, d -= A[jn+k]^2
	movq	$0, %r10			# r10 = k

.L_j_inner:
	cmpq	%r13, %r10
	jge	.L_j_inner_done

	movsd	(%rbx, %r10, 8), %xmm1	# xmm1 = A[jn+k]
	mulsd	%xmm1, %xmm1			# xmm1 = (A[jn+k])^2
	subsd	%xmm1, %xmm0			# d -= ...
	incl	%r10
	jmp	.L_j_inner

.L_j_inner_done:
	# if !(d > 0.0) return j+1
	# Compare d with 0: if d <= 0, return j+1
	# Use ucomisd with a zero register
	# Load zero into a register
	movsd	%zero_mem(%rip), %xmm1		# This won't work without a global zero.
	# Alternative: use xorpd to create 0.0
	xorpd	%xmm1, %xmm1			# xmm1 = 0.0
	ucomisd	%xmm1, %xmm0			# compare d with 0
	jbe	.L_return_j_plus_1

	# d = sqrt(d)
	sqrtsd	%xmm0, %xmm0

	# Store A[jn+j] = d
	movsd	%xmm0, (%rbx, %r13, 8)

	# for i = j+1 to n-1:
	movq	%r13, %r10
	addq	$1, %r10

.L_i_loop:
	cmpq	%r15, %r10
	jge	.L_i_done

	# in = i*n
	movq	%r10, %rax
	imulq	%r15, %rax
	lea	(%r14, %rax, 1), %rcx		# rcx = A + i*n

	# s = A[in+j]
	movsd	(%rcx, %r13, 8), %xmm1	# xmm1 = s = A[in+j]

	# for k = 0 to j-1: s -= A[in+k] * A[jn+k]
	movq	$0, %r8
.L_k_inner:
	cmpq	%r13, %r8
	jge	.L_k_inner_done

	movsd	(%rcx, %r8, 8), %xmm2	# xmm2 = A[in+k]
	movsd	(%rbx, %r8, 8), %xmm3	# xmm3 = A[jn+k]
	mulsd	%xmm3, %xmm2			# xmm2 = A[in+k] * A[jn+k]
	subsd	%xmm2, %xmm1			# s -= ...
	incl	%r8
	jmp	.L_k_inner

.L_k_inner_done:
	# A[in+j] = s / d
	divsd	%xmm0, %xmm1			# xmm1 = s / d
	movsd	%xmm1, (%rcx, %r13, 8)	# store

	incl	%r10
	jmp	.L_i_loop

.L_i_done:
	incl	%r12			# j++
	jmp	.L_j_loop

.L_return_j_plus_1:
	# return j + 1
	movq	%r12, %rax
	addq	$1, %rax
	jmp	.L_ret

.L_done:
	xorl	%eax, %eax

.L_ret:
	popq	%rbx
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size cholesky, .-cholesky

	.section .rodata
	.align 8
	.zero_mem:
	.long	0
	.long	0
	.previous
