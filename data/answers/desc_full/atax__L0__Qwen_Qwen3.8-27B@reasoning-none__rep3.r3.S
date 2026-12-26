	.text
	.globl	atax
	.type	atax, @function
atax:
	# System V calling convention:
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = x
	# %r8  = y
	# %r9  = tmp

	push	%rbp
	mov	%rsp, %rbp
	push	%r15
	push	%r14
	push	%r13
	push	%r12
	push	%r11
	push	%r10
	push	%rbx

	mov	%rdi, %r14		# r14 = m
	mov	%rsi, %r15		# r15 = n
	mov	%rdx, %r12		# r12 = A
	mov	%rcx, %r11		# r11 = x
	mov	%r8,  %r10		# r10 = y
	mov	%r9,  %rbx		# rbx = tmp

	# Zero y[0..n-1]
	mov	$0, %rax		# index
	mov	%r15, %rcx		# counter = n
	# use a simple loop to zero y
	xorpd	%xmm0, %xmm0
.Lzy:
	cmp	%rcx, %rax
	jge	.Lzy_end
	movsd	%xmm0, (%r10, %rax, 8)
	add	$1, %rax
	jmp	.Lzy
.Lzy_end:

	# Outer loop i = 0..m-1
	mov	$0, %rax
.Lout:
	cmp	%r14, %rax
	jge	.Ldone

	# Compute row pointer: A + i*n
	mov	%rax, %rcx
	imul	%r15, %rcx
	leaq	(%r12, %rcx, 1), %rcx	# rcx = A + i*n  (note: A is 8-byte per element, so i*n*8)
	# Actually A[i*n + j] means offset = (i*n + j) * 8
	# So we need rcx = r12 + (i*n) * 8
	# Let's redo:
	# offset = i * n * 8
	# rcx = i * n
	# then lea with scale 8

	mov	%rax, %rcx
	imul	%r15, %rcx
	shl	$3, %rcx
	add	%r12, %rcx		# rcx = A + i*n*8

	# Inner loop 1: tmp[i] = sum_j A[i*n+j] * x[j]
	mov	$0, %rdx		# j = 0
	mov	%r15, %rsi		# n
	xorpd	%xmm0, %xmm0		# sum = 0.0
.Lin1:
	cmp	%rsi, %rdx
	jge	.Lin1_end
	movsd	(%rcx, %rdx, 8), %xmm1		# xmm1 = A[i*n+j]
	movsd	(%r11, %rdx, 8), %xmm2		# xmm2 = x[j]
	mulsd	%xmm2, %xmm1			# xmm1 = A[i*n+j] * x[j]
	addsd	%xmm1, %xmm0			# sum += ...
	add	$1, %rdx
	jmp	.Lin1
.Lin1_end:

	# Store tmp[i] = xmm0
	movsd	%xmm0, (%rbx, %rax, 8)
	movsd	%xmm0, %xmm3			# xmm3 = tmp[i]

	# Inner loop 2: y[j] += A[i*n+j] * tmp[i]
	mov	$0, %rdx		# j = 0
.Lin2:
	cmp	%rsi, %rdx
	jge	.Lin2_end
	movsd	(%rcx, %rdx, 8), %xmm1		# xmm1 = A[i*n+j]
	mulsd	%xmm3, %xmm1			# xmm1 = A[i*n+j] * tmp[i]
	movsd	(%r10, %rdx, 8), %xmm2		# xmm2 = y[j]
	addsd	%xmm1, %xmm2			# xmm2 = y[j] + A[i*n+j]*tmp[i]
	movsd	%xmm2, (%r10, %rdx, 8)		# y[j] = updated
	add	$1, %rdx
	jmp	.Lin2
.Lin2_end:

	add	$1, %rax
	jmp	.Lout
.Ldone:

	pop	%rbx
	pop	%r10
	pop	%r11
	pop	%r12
	pop	%r13
	pop	%r14
	pop	%r15
	leave
	ret

	.size	atax, .-atax
	.ident	"GCC: (GNU) 12.0"
