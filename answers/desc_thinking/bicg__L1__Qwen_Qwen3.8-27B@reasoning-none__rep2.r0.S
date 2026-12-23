	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx
	movq	%rsi, %r12
	movq	%rdx, %r13
	movq	%rcx, %r14
	movq	%r8,  %r15
	movq	%r9,  %r11
	# %r10 = r base

	# Zero s: use rdi as temp pointer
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
	# r14 = s base (unchanged)

	# Main loop: for i in 0..n-1
	movq	$0, %rax
	cmpq	%r12, %rax
	je	.Ldone

.Lrow_loop:
	# row_ptr = A + i*m*8
	movq	%rax, %rcx
	imulq	%rbx, %rcx
	leaq	(%r13, %rcx, 8), %r8	# r8 = &A[i][0]

	# r_i = r[i]
	movsd	(%r10, %rax, 8), %xmm1

	# q_i = 0
	vxorpd	%xmm2, %xmm2, %xmm2

	# Inner loop over j=0..m-1
	movq	%rbx, %rcx		# rcx = m (j counter)
	movq	%r14, %r9		# r9 = &s[j]
	movq	%r11, %r10		# r10 = &p[j]  -- CONFLICT: r10 was r base!
	# Bug: r10 is r base. Let me use a different reg for p pointer.
	# Use rsi for p pointer, rdi for s pointer
	movq	%r14, %rdi		# rdi = &s[0]
	movq	%r11, %rsi		# rsi = &p[0]

.Linner:
	# j loop
	movsd	(%r8), %xmm3		# xmm3 = A[i][j]
	movsd	(%rsi), %xmm4		# xmm4 = p[j]
	mulsd	%xmm3, %xmm4		# xmm4 = A*p
	addsd	%xmm4, %xmm2		# xmm2 += A*p  (q_i)
	# s[j] += r_i * A[i][j]
	mulsd	%xmm1, %xmm3		# xmm3 = r_i * A[i][j]
	addsd	%xmm3, (%rdi)		# s[j] += r_i * A

	addq	$8, %r8
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jg	.Linner

	# Store q[i]
	movsd	%xmm2, (%r15, %rax, 8)

	incq	%rax
	cmpq	%r12, %rax
	jl	.Lrow_loop
.Ldone:

	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
