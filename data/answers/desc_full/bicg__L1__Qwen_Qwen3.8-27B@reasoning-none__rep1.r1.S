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
	# r10 = r

	# Step 1: Zero s[0..m-1]
	pxor	%xmm0, %xmm0
	movq	%r15, %rax		# rax points to s
	movq	%r12, %rcx		# rcx = m
	jmp	.Lzchk
.Lzl:
	movups	%xmm0, (%rax)
	addq	$16, %rax
	subq	$2, %rcx
.Lzchk:
	cmpq	$2, %rcx
	jae	.Lzl
	testq	$1, %rcx
	jne	.Lzd
	movups	%xmm0, (%rax)
.Lzd:

	# Step 2: For each row i
	movq	$0, %r8		# i = 0
.Lrow:
	cmpq	%r13, %r8
	jae	.Ldone

	# q[i] = 0 (will be overwritten, but keep for safety)
	# Actually we just compute dot product and store.

	# Dot product: dot = sum_{j=0}^{m-1} A[i*m+j] * p[j]
	movq	%r12, %rax		# rax = m
	movq	%r8, %rdi		# rdi = i
	# rdi = i*m
	mulq	%r12, %rdi
	addq	%r14, %rdi		# rdi = &A[i*m]

	pxor	%xmm0, %xmm0		# acc = 0
	movq	%rbx, %rsi		# rsi = p
	movq	$0, %rcx		# rcx = j = 0
.Ldot:
	cmpq	%rax, %rcx
	jae	.Ldotend
	movsd	(%rsi,%rcx,8), %xmm1
	mulsd	(%rdi,%rcx,8), %xmm1
	addsd	%xmm1, %xmm0
	addq	$1, %rcx
	jmp	.Ldot
.Ldotend:
	movsd	%xmm0, (%r11,%r8,8)

	# Now: for each j, s[j] += r[i] * A[i*m+j]
	movsd	(%r10,%r8,8), %xmm1	# xmm1 = r[i]
	movq	$0, %rcx		# rcx = j = 0
	movq	%r8, %rax		# rax = i
	# rax = i*m
	mulq	%r12, %rax
	addq	%r14, %rax		# rax = &A[i*m]

.Lsupdate:
	cmpq	%r12, %rcx
	jae	.Lsend
	movsd	(%rax,%rcx,8), %xmm2
	mulsd	%xmm1, %xmm2		# xmm2 = r[i] * A[i*m+j]
	addsd	(%r15,%rcx,8), %xmm2
	movsd	%xmm2, (%r15,%rcx,8)
	addq	$1, %rcx
	jmp	.Lsupdate
.Lsend:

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
