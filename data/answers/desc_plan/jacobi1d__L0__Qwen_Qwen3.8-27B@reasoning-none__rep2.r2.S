	.text
	.globl jacobi1d
	.type jacobi1d, @function

	# Constant: 1.0/3.0
	.section .rodata
	.align 16
.Lconst_inv3:
	.long 0x55555555, 0x3fd5

	.text
jacobi1d:
	# System V calling convention:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = pointer to A
	# %rcx = pointer to B

	# Move arguments to working registers
	movq	%rdx, %r8		# %r8 = A pointer
	movq	%rcx, %r9		# %r9 = B pointer
	movq	%rsi, %rax		# %rax = n
	movq	%rdi, %rcx		# %rcx = tsteps

	# Compute M = n - 2, the number of interior elements to update
	movq	%rax, %r10		# %r10 = M = n - 2
	subq	$2, %r10

	# Outer loop: for t = 0 to tsteps-1
	# %r11 = outer loop counter t
	movq	$0, %r11

.Louter_loop:
	cmpq	%rcx, %r11
	jge	.Ldone_outer

	# ===== Inner loop 1: Compute B[1..n-2] from A =====
	# %rdi = current index i (starting at 1)
	movq	$1, %rdi
	# %rsi = remaining count M
	movq	%r10, %rsi

.Lscalar_loop_B:
	cmpq	$0, %rsi
	je	.Ldone_B

	# Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	# Address of A[i] is %r8 + 8*i
	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r8, %rdx), %rdx	# %rdx = &A[i]

	# Load A[i-1], A[i], A[i+1]
	movsd	-8(%rdx), %xmm1	# A[i-1]
	movsd	(%rdx), %xmm2		# A[i]
	movsd	8(%rdx), %xmm3		# A[i+1]

	# Sum them
	addsd	%xmm2, %xmm1	# xmm1 = A[i-1] + A[i]
	addsd	%xmm3, %xmm1	# xmm1 = A[i-1] + A[i] + A[i+1]

	# Multiply by 1/3
	mulsd	.Lconst_inv3(%rip), %xmm1

	# Store to B[i]
	# Address of B[i] is %r9 + 8*i
	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r9, %rdx), %rdx
	movsd	%xmm1, (%rdx)

	# Increment i and decrement count
	incq	%rdi
	decq	%rsi
	jmp	.Lscalar_loop_B

.Ldone_B:
	# ===== Inner loop 2: Compute A[1..n-2] from B =====
	# Same structure, but swap A and B

	movq	$1, %rdi
	movq	%r10, %rsi

.Lscalar_loop_A:
	cmpq	$0, %rsi
	je	.Ldone_A

	# Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r9, %rdx), %rdx	# %rdx = &B[i]

	movsd	-8(%rdx), %xmm1	# B[i-1]
	movsd	(%rdx), %xmm2	# B[i]
	movsd	8(%rdx), %xmm3	# B[i+1]

	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1

	mulsd	.Lconst_inv3(%rip), %xmm1

	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r8, %rdx), %rdx
	movsd	%xmm1, (%rdx)

	incq	%rdi
	decq	%rsi
	jmp	.Lscalar_loop_A

.Ldone_A:
	# End of outer loop iteration
	incq	%r11
	jmp	.Louter_loop

.Ldone_outer:
	ret

	.size jacobi1d, .-jacobi1d
	.section .note.GNU-stack, "", @progbits
