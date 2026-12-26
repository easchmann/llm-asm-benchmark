	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	# void jacobi2d(long tsteps, long n, double *A, double *B)
	# arg0: tsteps in %rdi
	# arg1: n in %rsi
	# arg2: A in %rdx
	# arg3: B in %rcx

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %r12		# r12 = A
	movq	%rcx, %r13		# r13 = B
	movq	%rsi, %r14		# r14 = n
	movq	%rdi, %r15		# r15 = tsteps

	cmpq	$0, %r15
	je	.Ldone
	cmpq	$3, %r14
	jb	.Ldone

	# r8 = n-1 (loop limit for i and j: while idx < n-1)
	subq	$1, %r14
	movq	%r14, %r8		# r8 = n-1

.Louter:
	# Sweep 1: B[i][j] from A[i][j] and neighbors
	movq	$1, %rax
.Lsweep1_i:
	cmpq	%r8, %rax
	jae	.Lsweep1_done
	movq	$1, %rbx
.Lsweep1_j:
	cmpq	%r8, %rbx
	jae	.Lsweep1_i_end
	# offset = i*n + j
	movq	%r14, %r9
	imulq	%rax, %r9
	addq	%rbx, %r9
	# A[i][j]
	movsd	(%r12,%r9), %xmm0
	# A[i][j-1]
	movsd	-8(%r12,%r9), %xmm1
	addsd	%xmm1, %xmm0
	# A[i][j+1]
	movsd	8(%r12,%r9), %xmm2
	addsd	%xmm2, %xmm0
	# A[i+1][j] = (i+1)*n + j = i*n + n + j
	movq	%r14, %r9
	imulq	%rax, %r9
	addq	%rbx, %r9
	addq	%r14, %r9
	movsd	(%r12,%r9), %xmm3
	addsd	%xmm3, %xmm0
	# A[i-1][j] = (i-1)*n + j = i*n - n + j
	movq	%r14, %r9
	imulq	%rax, %r9
	addq	%rbx, %r9
	subq	%r14, %r9
	movsd	(%r12,%r9), %xmm3
	addsd	%xmm3, %xmm0
	# * 0.2
	movsd	.Lconst02(%rip), %xmm1
	mulsd	%xmm1, %xmm0
	# Store to B[i][j]
	movq	%r14, %r9
	imulq	%rax, %r9
	addq	%rbx, %r9
	movsd	%xmm0, (%r13,%r9)
	incl	%rbx
	jmp	.Lsweep1_j
.Lsweep1_i_end:
	incl	%rax
	jmp	.Lsweep1_i
.Lsweep1_done:

	# Sweep 2: A[i][j] from B[i][j] and neighbors
	movq	$1, %rax
.Lsweep2_i:
	cmpq	%r8, %rax
	jae	.Lsweep2_done
	movq	$1, %rbx
.Lsweep2_j:
	cmpq	%r8, %rbx
	jae	.Lsweep2_i_end
	movq	%r14, %r9
	imulq	%rax, %r9
	addq	%rbx, %r9
	# B[i][j]
	movsd	(%r13,%r9), %xmm0
	# B[i][j-1]
	movsd	-8(%r13,%r9), %xmm1
	addsd	%xmm1, %xmm0
	# B[i][j+1]
	movsd	8(%r13,%r9), %xmm2
	addsd	%xmm2, %xmm0
	# B[i+1][j]
	movq	%r14, %r9
	imulq	%rax, %r9
	addq	%rbx, %r9
	addq	%r14, %r9
	movsd	(%r13,%r9), %xmm3
	addsd	%xmm3, %xmm0
	# B[i-1][j]
	movq	%r14, %r9
	imulq	%rax, %r9
	addq	%rbx, %r9
	subq	%r14, %r9
	movsd	(%r13,%r9), %xmm3
	addsd	%xmm3, %xmm0
	# * 0.2
	movsd	.Lconst02(%rip), %xmm1
	mulsd	%xmm1, %xmm0
	# Store to A[i][j]
	movq	%r14, %r9
	imulq	%rax, %r9
	addq	%rbx, %r9
	movsd	%xmm0, (%r12,%r9)
	incl	%rbx
	jmp	.Lsweep2_j
.Lsweep2_i_end:
	incl	%rax
	jmp	.Lsweep2_i
.Lsweep2_done:

	decq	%r15
	jne	.Louter

.Ldone:
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	popq	%rbp
	ret

	.size	jacobi2d, .-jacobi2d

	.section .rodata
	.align 8
.Lconst02:
	.quad	0x3FC999999999999A	# 0.2

	.section .note.GNU-stack,"",@progbits
