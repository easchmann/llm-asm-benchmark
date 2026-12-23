	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx    # m
	movq	%rsi, %r12    # n
	movq	%rdx, %r13    # A
	movq	%rcx, %r14    # s
	movq	%r8,  %r15    # q
	movq	%r9,  %r11    # p (6th arg)
	movq	%r10, %r10    # r (7th arg)

	# Zero s: s[0..m-1] = 0
	movq	%r14, %rdi
	movq	%rbx, %rcx
	vxorpd	%xmm0, %xmm0, %xmm0
	movsd	%xmm0, (%rdi)
	decq	%rcx
	jle	.Lzeroed
.Lzero_loop:
	addq	$8, %rdi
	movsd	%xmm0, (%rdi)
	decq	%rcx
	jg	.Lzero_loop
.Lzeroed:

	# Main loop: for i in 0..n-1
	movq	$0, %rax
	cmpq	%r12, %rax
	je	.Ldone

.Lrow_loop:
	# row_ptr = A + i*m*8
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	leaq	(%r13, %rcx, 8), %rdx	# rdx = &A[i][0]

	# r_i = r[i]
	movsd	(%r10, %rax, 8), %xmm1

	# q_i = 0
	vxorpd	%xmm2, %xmm2, %xmm2

	# Inner loop over j=0..m-1
	movq	%rbx, %rcx		# rcx = m (j counter)
	movq	%r14, %rsi		# rsi = &s[0]
	movq	%r11, %rdi		# rdi = &p[0]
	movq	%rdx, %r9		# r9 = row pointer

.Linner:
	# j loop
	movsd	(%r9), %xmm3		# xmm3 = A[i][j]
	movsd	(%rdi), %xmm4		# xmm4 = p[j]
	mulsd	%xmm3, %xmm4		# xmm4 = A*p
	addsd	%xmm4, %xmm2		# xmm2 += A*p  (q_i)
	# s[j] += r_i * A[i][j]
	mulsd	%xmm1, %xmm3		# xmm3 = r_i * A[i][j]
	addsd	%xmm3, (%rsi)		# s[j] += r_i * A

	addq	$8, %r9
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rcx
	jg	.Linner

	# Store q[i]
	movsd	%xmm2, (%r15, %rax, 8)

	incq	%rax
	cmpq	%r12, %rax
	jl	.Lrow_loop
.Ldone:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
