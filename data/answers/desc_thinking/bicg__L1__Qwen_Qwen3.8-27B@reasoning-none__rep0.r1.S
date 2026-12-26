	.text
	.globl bicg
	.type bicg, @function

bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# System V AMD64 ABI:
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = s
	# r8  = q
	# r9  = p
	# [rsp+8] = r

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12

	# r is the 7th argument, at [rsp+8] on entry.
	# After pushing 5 regs (rbp, r15, r14, r13, r12), rsp has moved by 40.
	# Original [rsp+8] is now at [rsp+48], which is [rbp+8].
	movq	(%rbp, 8), %r11    # r11 = r

	# Save key parameters to callee-saved registers
	movq	%rdi, %r12    # r12 = m
	movq	%rsi, %r13    # r13 = n
	movq	%rdx, %r14    # r14 = A
	movq	%rcx, %r15    # r15 = s

	# Zero out s: m doubles
	# r15 = s, r12 = m
	movq	%r12, %rax
	movapd	%xmm0, %xmm0
	zero_s_loop:
	testq	%rax, %rax
	jle	zero_s_done
	movsd	%xmm0, (%r15)
	addq	$8, %r15
	decq	%rax
	jmp	zero_s_loop
	zero_s_done:

	# Restore s pointer for accumulation
	movq	%rcx, %r15    # r15 = s (original)

	# Main loop: for each row i (0 to n-1)
	movq	$0, %rax      # rax = i

outer_loop:
	cmpq	%r13, %rax    # i < n?
	je	outer_done

	# Compute row pointer: A + i * m * 8
	movq	%rax, %rbx
	imulq	%r12, %rbx   # rbx = i * m
	salq	$3, %rbx       # rbx = i * m * 8
	leaq	(%r14, %rbx), %r10   # r10 = &A[i][0]

	# q[i] = sum over j of A[i][j] * p[j]
	movapd	%xmm1, %xmm1   # sum = 0
	movq	%r12, %rcx     # rcx = j = 0
q_inner_loop:
	testq	%rcx, %rcx
	jge	q_inner_done
	# Load A[i][j]
	movsd	(%r10, %rcx, 8), %xmm2
	# Load p[j]
	movsd	(%r9, %rcx, 8), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	incq	%rcx
	jmp	q_inner_loop
q_inner_done:
	# Store q[i]
	movsd	%xmm1, (%r8, %rax, 8)

	# Load r[i]
	movsd	(%r11, %rax, 8), %xmm4   # xmm4 = r[i]

	# for each column j: s[j] += r[i] * A[i][j]
	movq	%r12, %rcx     # rcx = j = 0
s_inner_loop:
	testq	%rcx, %rcx
	jge	s_inner_done
	# Load A[i][j]
	movsd	(%r10, %rcx, 8), %xmm2
	# Multiply by r[i]
	mulsd	%xmm4, %xmm2
	# Add to s[j]
	addsd	(%r15, %rcx, 8), %xmm2
	movsd	%xmm2, (%r15, %rcx, 8)
	incq	%rcx
	jmp	s_inner_loop
s_inner_done:

	# Next row
	incq	%rax
	jmp	outer_loop
outer_done:

	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size bicg, .-bicg
