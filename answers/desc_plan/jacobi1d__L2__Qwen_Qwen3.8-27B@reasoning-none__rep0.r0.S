	.file	"jacobi1d.S"
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

jacobi1d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp

	movq	%rdi, %r12		# r12 = tsteps
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = ptr A
	movq	%rcx, %r15		# r15 = ptr B

.Louter:
	cmpq	$0, %r12
	jle	.Ldone

	# inner_cnt = n - 2
	leaq	-2(%r13), %rbx	# rbx = n - 2

	# Pass 1: A -> B, for i = 1 to n-2
	movq	$1, %r12
.Lp1:
	cmpq	%rbx, %r12
	jg	.Lp1done

	# i = r12, src base = r14 (A), dst base = r15 (B)
	# A[i-1]
	movq	%r12, %rax
	leaq	-1(%rax), %rax
	movsd	(%r14,%rax,8), %xmm1
	# A[i]
	movsd	(%r14,%r12,8), %xmm2
	# A[i+1]
	movq	%r12, %rax
	leaq	1(%rax), %rax
	movsd	(%r14,%rax,8), %xmm3
	# sum
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	# multiply by 1/3
	movsd	.LC0, %xmm4
	mulsd	%xmm4, %xmm1
	# store B[i]
	movsd	%xmm1, (%r15,%r12,8)

	incl	%r12
	jmp	.Lp1

.Lp1done:
	# Pass 2: B -> A, for i = 1 to n-2
	movq	$1, %r12
.Lp2:
	cmpq	%rbx, %r12
	jg	.Lp2done

	# i = r12, src base = r15 (B), dst base = r14 (A)
	movq	%r12, %rax
	leaq	-1(%rax), %rax
	movsd	(%r15,%rax,8), %xmm1
	movsd	(%r15,%r12,8), %xmm2
	movq	%r12, %rax
	leaq	1(%rax), %rax
	movsd	(%r15,%rax,8), %xmm3
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	movsd	.LC0, %xmm4
	mulsd	%xmm4, %xmm1
	movsd	%xmm1, (%r14,%r12,8)

	incl	%r12
	jmp	.Lp2

.Lp2done:
	decl	%r12
	jmp	.Louter

.Ldone:
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align 8
.LC0:
	.long	1431655765		# 0x55555555
	.long	1067221877		# 0x3FD55555

	.section	.note.GNU-stack,"",@progbits
