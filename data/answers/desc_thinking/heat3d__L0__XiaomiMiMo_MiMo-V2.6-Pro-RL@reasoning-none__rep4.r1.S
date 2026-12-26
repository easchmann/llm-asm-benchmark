	.text
	.globl	heat3d
	.type	heat3d, @function

heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r12		// r12 = n
	movq	%rdx, %r14		// r14 = A
	movq	%rcx, %r15		// r15 = B

	leaq	(,%rsi,8), %r11		// r11 = jStride
	movq	%rsi, %rax
	imulq	%rax, %rax
	leaq	(,%rax,8), %r10		// r10 = iStride

	leaq	-1(%rsi), %r8		// r8 = n-1

.Ltime_loop:
	testq	%rdi, %rdi
	jle	.Ldone

	movq	$1, %rsi
.Li1:
	cmpq	%r8, %rsi
	jge	.Lend_i1
	movq	$1, %rcx
.Lj1:
	cmpq	%r8, %rcx
	jge	.Lend_j1
	movq	$1, %r9
.Lk1:
	cmpq	%r8, %r9
	jge	.Lend_k1

	movq	%rsi, %rax
	imulq	%r12, %rax
	addq	%rcx, %rax
	imulq	%r12, %rax
	addq	%r9, %rax
	salq	$3, %rax

	leaq	(%r14, %rax), %rbx	// rbx = &A[i][j][k]

	vmovsd	0(%rbx), %xmm0
	vmovsd	8(%rbx), %xmm1
	vmovsd	-8(%rbx), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm3
	vmovsd	(%rbx,%r11), %xmm4
	vmovsd	-0(%rbx,%r11), %xmm5
