	.text
	.globl jacobi1d
	.p2align 4

	jacobi1d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r11      # r11 = tsteps
	movq	%rsi, %r10      # r10 = n
	movq	%rdx, %r12      # r12 = B
	movq	%rcx, %r13      # r13 = A
	leaq	-2(%r10), %r14  # r14 = n-2 (max index to write)

	testq	%r11, %r11
	jle	.Ldone

.Louter_loop:
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1..n-2
	# Source: A, Dest: B
	leaq	8(%r13), %r15   # r15 = &A[1] (start of A[i] for i=1)
	# We'll use r14 as the upper bound of i (i goes from 1 to n-2 inclusive)
	# Loop: for i = 1 to n-2
	# i = 1, 2, ..., n-2
	# Number of iterations = n-2
	# We'll use a forward loop
	movq	$1, %r15        # i = 1
.Lb_loop:
	# Check if i <= n-2
	cmpq	%r14, %r15
	jg	.Lb_loop_end
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
	# A[i-1] is at A + (i-1)*8
	# A[i] is at A + i*8
	# A[i+1] is at A + (i+1)*8
	movsd	-8(%r13,%r15,8), %xmm0   # A[i-1]
	addsd	(%r13,%r15,8), %xmm0      # A[i]
	addsd	8(%r13,%r15,8), %xmm0     # A[i+1]
	mulsd	.Lconst_one_third, %xmm0
	movsd	%xmm0, -8(%r12,%r15,8)   # B[i] = ...  (B + i*8)
	incq	%r15
	jmp	.Lb_loop
.Lb_loop_end:

	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1..n-2
	# Source: B, Dest: A
	movq	$1, %r15        # i = 1
.La_loop:
	cmpq	%r14, %r15
	jg	.La_loop_end
	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
	movsd	-8(%r12,%r15,8), %xmm0   # B[i-1]
	addsd	(%r12,%r15,8), %xmm0      # B[i]
	addsd	8(%r12,%r15,8), %xmm0     # B[i+1]
	mulsd	.Lconst_one_third, %xmm0
	movsd	%xmm0, -8(%r13,%r15,8)   # A[i] = ...
	incq	%r15
	jmp	.La_loop
.La_loop_end:

	decq	%r11
	jne	.Louter_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
	.p2align 3
.Lconst_one_third:
	.long	1082130432
	.long	0
	.size	.Lconst_one_third, 8

	.section .note.GNU-stack,"",@progbits
