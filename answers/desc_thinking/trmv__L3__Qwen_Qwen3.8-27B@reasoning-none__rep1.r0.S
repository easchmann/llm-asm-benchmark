	.text
	.globl trmv
	.type trmv, @function

trmv:
	# System V AMD64 ABI:
	#   %rdi = n
	#   %rsi = L (const double *)
	#   %rdx = x (const double *)
	#   %rcx = y (double *)

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8

	# r12 = n
	# r13 = L
	# r14 = x
	# r11 = y
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r11

	# If n <= 0, return
	cmpq	$0, %r12
	jle	.Lexit

	# Outer loop: i from n-1 down to 0
	movq	%r12, %r8
	decq	%r8

.Louter:
	# r8 = i
	# r10 = &L[i][0]
	movq	%r8, %rax
	mulq	%r12
	shlq	$3, %rax
	addq	%r13, %rax
	movq	%rax, %r10

	# r9 = &y[i]
	movq	%r8, %rax
	shlq	$3, %rax
	addq	%r11, %rax
	movq	%rax, %r9

	# Accumulator
	movq	$0, %xmm0

	# Inner loop: j from 0 to i
	movq	$0, %r15

.Linner:
	# r15 = j
	# &L[i][j] = r10 + j*8
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%r10, %rax

	# &x[j] = r14 + j*8
	movq	%r15, %rcx
	shlq	$3, %rcx
	addq	%r14, %rcx

	movsd	(%rax), %xmm1
	movsd	(%rcx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r15
	cmpq	%r8, %r15
	jle	.Linner

	# Store y[i]
	movsd	%xmm0, (%r9)

	# Next i
	decq	%r8
	js	.Ldone
	jmp	.Louter

.Ldone:
.Lexit:
	popl	%r8
	popl	%r9
	popl	%r10
	popl	%r11
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	popq	%rbp
	ret

	.size trmv, .-trmv
