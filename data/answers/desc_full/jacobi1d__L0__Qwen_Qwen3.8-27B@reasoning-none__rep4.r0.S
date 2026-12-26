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
	leaq	-1(%r10), %r12  # r12 = n-1

	testq	%r11, %r11
	jle	.Ldone

.Louter_loop:
	# B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1..n-2
	leaq	1(%rdx), %r13   # r13 = &B[1]
	leaq	(%rcx), %r14    # r14 = &A[0]
	movq	%r12, %r15      # r15 = i (loop index)

	# Load 1/3.0 constant
	movsd	.Lconst_one_third, %xmm0

.Lb_loop:
	testq	%r15, %r15
	jle	.Lb_loop_end
	# i = r15
	movsd	8(%r14,%r15,8), %xmm1   # A[i+1]
	movsd	(%r14,%r15,8), %xmm2    # A[i]
	addsd	%xmm2, %xmm1
	movsd	-8(%r14,%r15,8), %xmm2  # A[i-1]
	addsd	%xmm2, %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r13,%r15,8)    # B[i] = ...
	decq	%r15
	jmp	.Lb_loop

.Lb_loop_end:
	# A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1..n-2
	leaq	1(%rcx), %r13   # r13 = &A[1]
	leaq	(%rdx), %r14    # r14 = &B[0]
	movq	%r12, %r15      # r15 = i

.La_loop:
	testq	%r15, %r15
	jle	.La_loop_end
	movsd	8(%r14,%r15,8), %xmm1   # B[i+1]
	movsd	(%r14,%r15,8), %xmm2    # B[i]
	addsd	%xmm2, %xmm1
	movsd	-8(%r14,%r15,8), %xmm2  # B[i-1]
	addsd	%xmm2, %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r13,%r15,8)    # A[i] = ...
	decq	%r15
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
