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

	# Local variable pointers/registers
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = x
	# %r8  = y
	# %r9  = tmp

	# We'll use:
	# %rbx = m (saved)
	# %r12 = n (saved)
	# %r13 = A pointer
	# %r14 = x pointer
	# %r15 = y pointer
	# %r10 = tmp pointer
	# %r11 = i index
	# %r10 will be tmp, let me re-plan

	# Let me use clearer register assignments:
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
	# y is at %r15, n elements
	movq	%r12, %rcx
	jmp	.Lzero_y_done
.Lzero_y_loop:
	movsd	(%r15), %xmm0
	# Just set to 0.0
	movsd	(%r15), %xmm0
	ucomisd	%xmm0, %xmm0
	# Actually simpler: just store 0.0
	# Let me restart this zeroing

	# Zero y[0..n-1]:
.Lzero_y:
	cmpq	$0, %r12
	jle	.Lzero_y_done
	movsd	$0.0, (%r15)
	addq	$8, %r15
	decq	%r12
	jne	.Lzero_y
.Lzero_y_done:

	# Now main loop: for i = 0; i < m; i++
	movq	$0, %r11
	cmpq	%rbx, %r11
	jge	.Ldone

.Louter_loop:
	# For each i, compute tmp[i] = sum_j A[i*n + j] * x[j]
	# Then for each j, y[j] += A[i*n + j] * tmp[i]

	# Compute row pointer for A[i*n]
	# row_ptr = A + i*n
	mulq	%r12, %r11		# %r11 = i * n
	# Need to save i for later
	movq	%r11, %rax		# %rax = i*n
	leaq	(%r13, %rax), %rax	# %rax = A + i*n = pointer to A[i][0]
	movq	%rax, %rsi		# %rsi = row pointer (temporary)

	# tmp[i] = 0.0
	# tmp is at %r10, element i is at tmp + i*8
	movq	%r11, %rdx
	salq	$3, %rdx			# %rdx = i * 8
	leaq	(%r10, %rdx), %rdx	# %rdx = &tmp[i]
	movsd	$0.0, (%rdx)

	# Sum loop: j = 0..n-1, tmp[i] += A[row + j] * x[j]
	movq	$0, %r11			# j = 0
	movq	%rsi, %rax		# %rax = current A[row + j] pointer
	movq	%r14, %rcx		# %rcx = current x[j] pointer
	cmpq	%r12, %r11
	jge	.Lcompute_tmp_done

.Lcompute_tmp_inner:
	movsd	(%rax), %xmm0		# xmm0 = A[i*n + j]
	movsd	(%rcx), %xmm1		# xmm1 = x[j]
	mulsd	%xmm1, %xmm0		# xmm0 = A * x
	addsd	%xmm0, (%rdx)		# tmp[i] += A * x
	addq	$8, %rax
	addq	$8, %rcx
	incq	%r11
	cmpq	%r12, %r11
	jl	.Lcompute_tmp_inner
.Lcompute_tmp_done:

	# Now load tmp[i] into a register
	movsd	(%rdx), %xmm0		# xmm0 = tmp[i]

	# Update y[j] += A[i*n + j] * tmp[i] for j = 0..n-1
	movq	$0, %r11			# j = 0
	movq	%rsi, %rax		# %rax = A[i*n + j] pointer
	movq	%r15, %rcx		# %rcx = y[j] pointer
	cmpq	%r12, %r11
	jge	.Lupdate_y_done

.Lupdate_y_inner:
	movsd	(%rax), %xmm1		# xmm1 = A[i*n + j]
	mulsd	%xmm0, %xmm1		# xmm1 = A * tmp[i]
	addsd	%xmm1, (%rcx)		# y[j] += A * tmp[i]
	addq	$8, %rax
	addq	$8, %rcx
	incq	%r11
	cmpq	%r12, %r11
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
