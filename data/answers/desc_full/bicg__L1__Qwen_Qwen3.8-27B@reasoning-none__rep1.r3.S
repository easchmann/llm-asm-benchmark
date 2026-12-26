	.text
	.globl bicg
	.type bicg, @function

bicg:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	subq	$8, %rsp
	andq	$-16, %rsp

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = s
	movq	%r8,  %r11		# r11 = q
	movq	%r9,  %rbx		# rbx = p
	# %r10 = r (7th arg)

	# Save original r pointer (since we'll use %r10 for r)
	# r10 is already r

	# Step 1: Zero s[0..m-1]
	movq	%r15, %rax		# rax = s
	movq	%r12, %rcx		# rcx = m
.Lzero:
	testq	%rcx, %rcx
	jle	.Lzero_end
	movsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%rcx
	jmp	.Lzero
.Lzero_end:

	# Step 2: For each row i from 0 to n-1
	movq	$0, %r8		# r8 = i
.Lrow:
	cmpq	%r13, %r8
	jae	.Ldone

	# Compute &A[i*m]
	movq	%r8, %rax
	imulq	%r12, %rax		# rax = i * m
	leaq	(%r14,%rax,8), %rax  # rax = &A[i*m]

	# Dot product: q[i] = sum_j A[i*m+j] * p[j]
	pxor	%xmm0, %xmm0		# accumulator
	movq	%r12, %rcx		# rcx = j = m
.Ldot:
	testq	%rcx, %rcx
	jle	.Ldot_end
	decq	%rcx			# j = rcx-1
	movsd	(%rax,%rcx,8), %xmm1  # A[i*m+j]
	movsd	(%rbx,%rcx,8), %xmm2  # p[j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	jmp	.Ldot
.Ldot_end:
	movsd	%xmm0, (%r11,%r8,8)  # q[i] = dot

	# Update s[j] += r[i] * A[i*m+j]
	movsd	(%r10,%r8,8), %xmm1  # xmm1 = r[i]
	movq	%r12, %rcx		# rcx = m
.Ls_update:
	testq	%rcx, %rcx
	jle	.Ls_end
	decq	%rcx			# j = rcx-1
	movsd	(%rax,%rcx,8), %xmm2  # A[i*m+j]
	mulsd	%xmm1, %xmm2		# xmm2 = r[i] * A[i*m+j]
	addsd	(%r15,%rcx,8), %xmm2  # xmm2 += s[j]
	movsd	%xmm2, (%r15,%rcx,8)  # s[j] = xmm2
	jmp	.Ls_update
.Ls_end:

	# Next row
	addq	$1, %r8
	jmp	.Lrow

.Ldone:
	addq	$8, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	retq

	.size bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
