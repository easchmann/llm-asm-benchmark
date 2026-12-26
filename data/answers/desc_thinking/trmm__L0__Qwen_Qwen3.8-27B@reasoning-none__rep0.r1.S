	.file	"trmm.S"
	.globl	trmm
	.type	trmm, @function
	.text
	.p2align 4

trmm:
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
	pushq	%rbx
	pushq	%rax

	# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movsd	%xmm0, -32(%rbp)	# save alpha
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# B

	movq	$0, %rbx		# i = 0
.Li_loop:
	cmpq	%r12, %rbx
	je	.Ldone

	# r9 = i * n
	movq	%rbx, %r9
	imulq	%r13, %r9		# r9 = i * n
	leaq	(%r15, %r9, 8), %r9	# r9 = &B[i*n] (row i of B)

	movq	$0, %r8		# j = 0
.Lj_loop:
	cmpq	%r13, %r8
	je	.Lnext_i

	leaq	(%r9, %r8, 8), %r10	# r10 = &B[i*n+j]
	movsd	(%r10), %xmm1		# xmm1 = B[i*n+j]

	# k from i+1 to m-1
	movq	%rbx, %r11
	addq	$1, %r11		# k = i+1

.Lk_loop:
	cmpq	%r12, %r11
	je	.Lend_k

	# A[k*m + i]
	# Compute A index: k*m + i
	movq	%r11, %rax
	imulq	%r12, %rax		# rax = k * m
	addq	%rbx, %rax		# rax = k * m + i
	leaq	(%r14, %rax, 8), %rax	# rax = &A[k*m+i]
	movsd	(%rax), %xmm2		# xmm2 = A[k*m+i]

	# B[k*n + j]
	movq	%r11, %rax
	imulq	%r13, %rax		# rax = k * n
	addq	%r8, %rax		# rax = k * n + j
	leaq	(%r15, %rax, 8), %rax	# rax = &B[k*n+j]
	mulsd	(%rax), %xmm2		# xmm2 *= B[k*n+j]
	addsd	%xmm2, %xmm1		# xmm1 += ...

	addq	$1, %r11
	jmp	.Lk_loop

.Lend_k:
	# Multiply by alpha
	movsd	-32(%rbp), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	%xmm1, (%r10)		# store back

	addq	$1, %r8
	jmp	.Lj_loop

.Lnext_i:
	addq	$1, %rbx
	jmp	.Li_loop

.Ldone:
	popl	%rax
	popl	%rbx
	popl	%r8
	popl	%r9
	popl	%r10
	popl	%r11
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	popl	%rbp
	ret

	.size	trmm, .-trmm
	.type	trmm, @function
