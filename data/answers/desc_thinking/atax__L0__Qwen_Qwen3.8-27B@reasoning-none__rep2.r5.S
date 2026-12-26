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
	movsd	.Lzero_double(%rip), %xmm0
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
	leaq	(%r13, %rax, 8), %r9	# r9 = A + i*n*8 = pointer to A[i][0]
	# Wait, A is const double *, so each element is 8 bytes. A[i*n + j] is at A + (i*n+j)*8
	# So A[i*n] is at A + i*n*8. The leaq above is correct: r9 = r13 + rax*8 where rax = i*n
	# But leaq syntax: leaq (base, index, scale), dest
	# We want r9 = r13 + (i*n) * 8 = r13 + rax * 8
	# So: leaq (%r13, %rax, 8), %r9

	# tmp[i] = 0.0
	# tmp is at %r10, element i is at tmp + i*8
	movq	%r11, %rdx
	salq	$3, %rdx			# rdx = i * 8
	leaq	(%r10, %rdx), %rdx	# rdx = &tmp[i]
	movsd	.Lzero_double(%rip), %xmm0
	movsd	%xmm0, (%rdx)

	# Sum loop: j = 0..n-1, tmp[i] += A[row + j] * x[j]
	movq	$0, %rcx			# j = 0
	movq	%r14, %r8		# r8 = x pointer
	cmpq	%r12, %rcx
	jge	.Lcompute_tmp_done

.Lcompute_tmp_inner:
	movsd	(%r9), %xmm0		# xmm0 = A[i*n + j]
	movsd	(%r8), %xmm1		# xmm1 = x[j]
	mulsd	%xmm1, %xmm0		# xmm0 = A * x
	movsd	(%rdx), %xmm2		# xmm2 = tmp[i]
	addsd	%xmm0, %xmm2		# xmm2 = tmp[i] + A*x
	movsd	%xmm2, (%rdx)		# store back tmp[i]
	addq	$8, %r9
	addq	$8, %r8
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lcompute_tmp_inner
.Lcompute_tmp_done:

	# Now load tmp[i] into a register
	movsd	(%rdx), %xmm0		# xmm0 = tmp[i]

	# Update y[j] += A[i*n + j] * tmp[i] for j = 0..n-1
	# We need to re-read A[i*n + j] from the start of row i
	# Recalculate the row start pointer
	movq	%r11, %rax
	imulq	%r12, %rax		# rax = i * n
	leaq	(%r13, %rax, 8), %r9	# r9 = A + i*n*8

	movq	$0, %rcx			# j = 0
	movq	%r15, %r8		# r8 = y[j] pointer
	cmpq	%r12, %rcx
	jge	.Lupdate_y_done

.Lupdate_y_inner:
	movsd	(%r9), %xmm1		# xmm1 = A[i*n + j]
	mulsd	%xmm0, %xmm1		# xmm1 = A * tmp[i]
	movsd	(%r8), %xmm2		# xmm2 = y[j]
	addsd	%xmm1, %xmm2		# xmm2 = y[j] + A*tmp[i]
	movsd	%xmm2, (%r8)		# store back y[j]
	addq	$8, %r9
	addq	$8, %r8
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
.Lzero_double:
	.long	0
	.long	0
	.previous
