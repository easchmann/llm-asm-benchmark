	.text
	.globl	atax
	.type	atax, @function

atax:
	# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	# System V AMD64 ABI:
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = x
	# %r8  = y
	# %r9  = tmp

	# Save callee-saved registers we will use
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%rbx

	# Register assignments:
	# %rbx = m
	# %r12 = n
	# %r13 = A
	# %r14 = x
	# %r15 = y
	# %r10 = tmp
	# %r11 = loop variable i

	movq	%rdi, %rbx
	movq	%rsi, %r12
	movq	%rdx, %r13
	movq	%rcx, %r14
	movq	%r8,	%r15
	movq	%r9,	%r10

	# Zero out y[0..n-1]
	movq	%r12, %rax		# rax = n
	movq	%r15, %rdx		# rdx = y pointer
	cmpq	$0, %rax
	jle	.Lzero_y_done
.Lzero_y_loop:
	movsd	%.Lzero_double, %xmm0
	movsd	%xmm0, (%rdx)
	addq	$8, %rdx
	decq	%rax
	cmpq	$0, %rax
	jg	.Lzero_y_loop
.Lzero_y_done:

	# Main loop: for i = 0; i < m; i++
	movq	$0, %r11
	cmpq	%rbx, %r11
	jge	.Ldone

.Louter_loop:
	# For each i, compute tmp[i] = sum_j A[i*n + j] * x[j]
	# Then for each j, y[j] += A[i*n + j] * tmp[i]

	# Compute row pointer for A[i*n]
	movq	%r11, %rax
	imulq	%r12, %rax		# rax = i * n
	leaq	(%r13, %rax), %r14	# r14 = A + i*n = pointer to A[i][0]

	# tmp[i] = 0.0
	# tmp is at %r10, element i is at tmp + i*8
	movq	%r11, %rdx
	salq	$3, %rdx			# rdx = i * 8
	leaq	(%r10, %rdx), %rdx	# rdx = &tmp[i]
	movsd	%.Lzero_double, %xmm0
	movsd	%xmm0, (%rdx)

	# Sum loop: j = 0..n-1, tmp[i] += A[row + j] * x[j]
	movq	$0, %rcx			# j = 0 (using rcx as j to avoid clobbering r11)
	movq	%r14, %rax		# rax = current A[row + j] pointer
	movq	%r15, %rdx		# Wait, r15 is y, we need x pointer
	# Actually x is at %r14? No, %r14 was x originally but we overwrote it with row pointer
	# Let's fix register usage. We need to be careful.
	# Let's use:
	# %rax = A row pointer
	# %rbx = x pointer (we saved original x in r14, but let's reassign)
	
	# Let me redo register allocation more carefully
	# %rbx = m
	# %r12 = n
	# %r13 = A
	# %r14 = x (original)
	# %r15 = y
	# %r10 = tmp
	# %r11 = i
	# We can use:
	# %rax = A row pointer
	# %rdx = tmp[i] pointer
	# %rcx = j counter
	# %r8 = x pointer (temporary, since x is in r14)
	# %r9 = y pointer (temporary, since y is in r15)
	
	# Let's restart the inner loops with correct registers
	movq	%r14, %r8		# r8 = x pointer
	movq	%r15, %r9		# r9 = y pointer
	
	movq	$0, %rcx			# j = 0
	movq	%r14, %rax		# rax = A row pointer (A[i*n + 0])
	cmpq	%r12, %rcx
	jge	.Lcompute_tmp_done

.Lcompute_tmp_inner:
	movsd	(%rax), %xmm0		# xmm0 = A[i*n + j]
	movsd	(%r8), %xmm1		# xmm1 = x[j]
	mulsd	%xmm1, %xmm0		# xmm0 = A * x
	addsd	%xmm0, (%rdx)		# tmp[i] += A * x
	addq	$8, %rax
	addq	$8, %r8
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lcompute_tmp_inner
.Lcompute_tmp_done:

	# Now load tmp[i] into a register
	movsd	(%rdx), %xmm0		# xmm0 = tmp[i]

	# Update y[j] += A[i*n + j] * tmp[i] for j = 0..n-1
	movq	$0, %rcx			# j = 0
	movq	%r14, %rax		# rax = A[i*n + j] pointer
	movq	%r15, %r9		# r9 = y[j] pointer
	cmpq	%r12, %rcx
	jge	.Lupdate_y_done

.Lupdate_y_inner:
	movsd	(%rax), %xmm1		# xmm1 = A[i*n + j]
	mulsd	%xmm0, %xmm1		# xmm1 = A * tmp[i]
	addsd	%xmm1, (%r9)		# y[j] += A * tmp[i]
	addq	$8, %rax
	addq	$8, %r9
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lupdate_y_inner
.Lupdate_y_done:

	# Increment i and loop
	addq	$1, %r11
	cmpq	%rbx, %r11
	jl	.Louter_loop

.Ldone:
	# Restore registers
	popq	%rbx
	popq	%r10
	popq	%r11
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size	atax, .-atax

	.section .rodata
	.align 8
%.Lzero_double:
	.long	0
	.long	0
	.previous
