	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	# Function: void jacobi1d(long tsteps, long n, double *A, double *B)
	# Calling convention (System V x86-64):
	#   rdi = tsteps
	#   rsi = n
	#   rdx = A (pointer)
	#   rcx = B (pointer)

jacobi1d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Save arguments to callee-saved registers
	movq	%rdi, %r12   # r12 = tsteps
	movq	%rsi, %r13   # r13 = n
	movq	%rdx, %r14   # r14 = A
	movq	%rcx, %r15   # r15 = B

	# n-1, since we loop i from 1 to n-2 (inclusive), i.e., i < n-1
	leaq	-1(%r13), %r11  # r11 = n - 1

	# Outer loop: tsteps times
	movq	$0, %r10     # r10 = outer loop counter (0 to tsteps-1)

.Louter_loop:
	cmpq	%r12, %r10
	jge	.Louter_done

	# === First inner loop: compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2 ===
	movq	$1, %r9      # r9 = i

.Linner1:
	cmpq	%r11, %r9
	jge	.Linner1_done

	# A[i-1]
	movq	%r9, %rax
	decq	%rax
	leaq	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm0

	# A[i]
	movq	%r9, %rax
	leaq	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm1

	# A[i+1]
	movq	%r9, %rax
	incq	%rax
	leaq	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm2

	# sum = xmm0 + xmm1 + xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0

	# result = sum / 3
	divsd	.LLC1(%rip), %xmm0

	# Store to B[i]
	movq	%r9, %rax
	leaq	(%r15, %rax, 8), %rax
	movsd	%xmm0, (%rax)

	incq	%r9
	jmp	.Linner1

.Linner1_done:
	# === Second inner loop: compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2 ===
	movq	$1, %r9      # r9 = i

.Linner2:
	cmpq	%r11, %r9
	jge	.Linner2_done

	# B[i-1]
	movq	%r9, %rax
	decq	%rax
	leaq	(%r15, %rax, 8), %rax
	movsd	(%rax), %xmm0

	# B[i]
	movq	%r9, %rax
	leaq	(%r15, %rax, 8), %rax
	movsd	(%rax), %xmm1

	# B[i+1]
	movq	%r9, %rax
	incq	%rax
	leaq	(%r15, %rax, 8), %rax
	movsd	(%rax), %xmm2

	# sum = xmm0 + xmm1 + xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0

	# result = sum / 3
	divsd	.LLC1(%rip), %xmm0

	# Store to A[i]
	movq	%r9, %rax
	leaq	(%r14, %rax, 8), %rax
	movsd	%xmm0, (%rax)

	incq	%r9
	jmp	.Linner2

.Linner2_done:
	# End of one Jacobi iteration
	incq	%r10
	jmp	.Louter_loop

.Louter_done:
	# Restore registers
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align 8
.LLC1:
	# 3.0 as double
	.quad	0x4008000000000000

	.section	.note.GNU-stack,"",@progbits
