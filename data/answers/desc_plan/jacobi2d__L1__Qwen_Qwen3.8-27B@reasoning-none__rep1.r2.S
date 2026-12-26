# x86-64 Linux, AT&T syntax
# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

	# Constants in read-only data
	.section	.rodata
.LC0:
	.quad	0.2

	.text
jacobi2d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Save arguments
	movq	%rdi, %r12		# tsteps
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A base
	movq	%rcx, %r15		# B base

	# Load constant 0.2 into xmm14
	vmovsd	.LC0(%rip), %xmm14

	# Compute row stride in bytes: n*8
	movq	%r13, %rbx
	salq	$3, %rbx		# rbx = n*8

	# m = n-2 (number of interior rows, also interior cols)
	leaq	-2(%r13), %rax	# rax = m

	# If m <= 0, do nothing
	cmpq	$0, %rax
	jle	.Lexit

	# Outer loop counter: tsteps
	movq	%r12, %r8
	jmp	.Lcheck_outer

.Louter_loop:
	# --- Sweep 1: A -> B ---
	movl	$1, %esi		# i = 1
	jmp	.Ls1_row_check

.Ls1_row:
	# Row pointers for source A, dest B
	movq	%rsi, %rdx
	imulq	%r13, %rdx		# rdx = i*n
	salq	$3, %rdx		# rdx = i*n*8
	addq	%r14, %rdx		# rdx = A_curr
	movq	%rdx, %r8		# r8 = A_curr
	movq	%rdx, %r9
	subq	%rbx, %r9		# r9 = A_prev
	movq	%rdx, %r10
	addq	%rbx, %r10		# r10 = A_next

	movq	%rsi, %rdx
	imulq	%r13, %rdx
	salq	$3, %rdx
	addq	%r15, %rdx		# rdx = B_curr (dest)
	movq	%rdx, %rcx		# rcx = B_curr (dest)

	# Inner column loop for sweep 1
	movl	$1, %edi		# j = 1
	jmp	.Ls1_col_check

.Ls1_col:
	# Process element (i, j)
	movq	%rdi, %rax
	salq	$3, %rax		# rax = j*8

	# A[i][j]
	leaq	(%r8, %rax), %rdx
	vmovsd	(%rdx), %xmm0

	# A[i][j-1]
	leaq	-8(%rdx), %rdx
	vmovsd	(%rdx), %xmm1

	# A[i][j+1]
	leaq	16(%rdx), %rdx
	vmovsd	(%rdx), %xmm2

	# A[i-1][j]
	leaq	(%r9, %rax), %rdx
	vmovsd	(%rdx), %xmm3

	# A[i+1][j]
	leaq	(%r10, %rax), %rdx
	vmovsd	(%rdx), %xmm4

	# Sum
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm4, %xmm0, %xmm0

	# Multiply by 0.2
	vmulsd	%xmm14, %xmm0, %xmm0

	# Store to B[i][j]
	leaq	(%rcx, %rax), %rdx
	vmovsd	%xmm0, (%rdx)

	incl	%edi
.Ls1_col_check:
	cmpl	%eax, %edi
	jle	.Ls1_col

	incl	%esi
.Ls1_row_check:
	cmpl	%eax, %esi
	jle	.Ls1_row

	# --- Sweep 2: B -> A ---
	movl	$1, %esi		# i = 1
	jmp	.Ls2_row_check

.Ls2_row:
	# Row pointers for source B, dest A
	movq	%rsi, %rdx
	imulq	%r13, %rdx
	salq	$3, %rdx
	addq	%r15, %rdx		# rdx = B_curr
	movq	%rdx, %r8		# r8 = B_curr (source)
	movq	%rdx, %r9
	subq	%rbx, %r9		# r9 = B_prev
	movq	%rdx, %r10
	addq	%rbx, %r10		# r10 = B_next

	movq	%rsi, %rdx
	imulq	%r13, %rdx
	salq	$3, %rdx
	addq	%r14, %rdx		# rdx = A_curr (dest)
	movq	%rdx, %rcx		# rcx = A_curr (dest)

	movl	$1, %edi		# j = 1
	jmp	.Ls2_col_check

.Ls2_col:
	# A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
	movq	%rdi, %rax
	salq	$3, %rax		# rax = j*8

	# B[i][j]
	leaq	(%r8, %rax), %rdx
	vmovsd	(%rdx), %xmm0

	# B[i][j-1]
	leaq	-8(%rdx), %rdx
	vmovsd	(%rdx), %xmm1

	# B[i][j+1]
	leaq	16(%rdx), %rdx
	vmovsd	(%rdx), %xmm2

	# B[i-1][j]
	leaq	(%r9, %rax), %rdx
	vmovsd	(%rdx), %xmm3

	# B[i+1][j]
	leaq	(%r10, %rax), %rdx
	vmovsd	(%rdx), %xmm4

	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm4, %xmm0, %xmm0

	vmulsd	%xmm14, %xmm0, %xmm0

	leaq	(%rcx, %rax), %rdx
	vmovsd	%xmm0, (%rdx)

	incl	%edi
.Ls2_col_check:
	cmpl	%eax, %edi
	jle	.Ls2_col

	incl	%esi
.Ls2_row_check:
	cmpl	%eax, %esi
	jle	.Ls2_row

	# Decrement outer counter
	decq	%r8
.Lcheck_outer:
	cmpq	$0, %r8
	jg	.Louter_loop

.Lexit:
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.size	jacobi2d, .-jacobi2d
	.section	.note.GNU-stack,"",@progbits
