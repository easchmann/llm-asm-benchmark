	.file	"jacobi2d.s"
	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	# System V ABI:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A
	# %rcx = B

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# tsteps
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# B

	# If tsteps <= 0, return
	cmpq	$0, %r12
	jle	.Ldone

	# Load constant 0.2
	movsd	.Lc02(%rip), %xmm0

.Louter_loop:
	# --- Phase 1: compute B from A ---
	# i = 1; i < n-1; i++
	movq	$1, %rax
	movq	%r13, %rcx
	decq	%rcx		# n-1

.Lphase1_i:
	cmpq	%rcx, %rax		# i >= n-1?
	jge	.Lphase1_done

	# Compute row offset for A: i * n
	movq	%r13, %rdx
	mulq	%rax, %rdx		# rdx = i * n

	# row A: r14 + rdx
	# row B: r15 + rdx
	# We'll iterate j from 1 to n-2
	movq	$1, %rbx

.Lphase1_j:
	cmpq	%rcx, %rbx		# j >= n-1?
	jge	.Lphase1_i_next

	# Compute index = i*n + j
	movq	%rdx, %r8
	addq	%rbx, %r8		# r8 = i*n + j

	# Load A[i][j]
	movsd	(%r14,%r8,8), %xmm1
	# Load A[i][j-1]
	movsd	-8(%r14,%r8,8), %xmm2
	addsd	%xmm2, %xmm1
	# Load A[i][j+1]
	movsd	8(%r14,%r8,8), %xmm2
	addsd	%xmm2, %xmm1
	# Load A[i+1][j]
	movq	%rdx, %r9
	addq	%r13, %r9		# (i+1)*n
	addq	%rbx, %r9		# (i+1)*n + j
	movsd	(%r14,%r9,8), %xmm2
	addsd	%xmm2, %xmm1
	# Load A[i-1][j]
	subq	%r13, %rdx		# (i-1)*n
	addq	%rbx, %rdx		# wait, we already have rdx = i*n, so (i-1)*n = rdx - n
	# Actually let me recompute properly
	# r8 = i*n + j
	# (i-1)*n + j = r8 - n
	movq	%r8, %r9
	subq	%r13, %r9		# (i-1)*n + j
	movsd	(%r14,%r9,8), %xmm2
	addsd	%xmm2, %xmm1

	mulsd	%xmm0, %xmm1

	# Store to B[i*n+j]
	movq	%rdx, %r9		# rdx = i*n (original)
	addq	%rbx, %r9		# i*n + j
	movsd	%xmm1, (%r15,%r9,8)

.Lphase1_j_next:
	incl	%rbx
	jmp	.Lphase1_j

.Lphase1_i_next:
	incl	%rax
	jmp	.Lphase1_i

.Lphase1_done:

	# --- Phase 2: compute A from B ---
	movq	$1, %rax

.Lphase2_i:
	cmpq	%rcx, %rax		# i >= n-1?
	jge	.Lphase2_done

	movq	%r13, %rdx
	mulq	%rax, %rdx		# rdx = i * n

	movq	$1, %rbx

.Lphase2_j:
	cmpq	%rcx, %rbx		# j >= n-1?
	jge	.Lphase2_i_next

	movq	%rdx, %r8
	addq	%rbx, %r8		# r8 = i*n + j

	# Load B[i][j]
	movsd	(%r15,%r8,8), %xmm1
	# Load B[i][j-1]
	movsd	-8(%r15,%r8,8), %xmm2
	addsd	%xmm2, %xmm1
	# Load B[i][j+1]
	movsd	8(%r15,%r8,8), %xmm2
	addsd	%xmm2, %xmm1
	# Load B[i+1][j]
	movq	%r8, %r9
	addq	%r13, %r9		# (i+1)*n + j
	movsd	(%r15,%r9,8), %xmm2
	addsd	%xmm2, %xmm1
	# Load B[i-1][j]
	movq	%r8, %r9
	subq	%r13, %r9		# (i-1)*n + j
	movsd	(%r15,%r9,8), %xmm2
	addsd	%xmm2, %xmm1

	mulsd	%xmm0, %xmm1

	# Store to A[i*n+j]
	movq	%rdx, %r9
	addq	%rbx, %r9
	movsd	%xmm1, (%r14,%r9,8)

.Lphase2_j_next:
	incl	%rbx
	jmp	.Lphase2_j

.Lphase2_i_next:
	incl	%rax
	jmp	.Lphase2_i

.Lphase2_done:

	# Decrement tsteps and check
	decq	%r12
	jg	.Louter_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size	jacobi2d, .-jacobi2d

	.section	.rodata
.Lc02:
	.long	0x00000000		# lower 32 bits of 0.2
	.long	0x3FC9999A		# upper 32 bits of 0.2 (0x3FC999999999999A)
	.size	.Lc02, 8

	.section	.note.GNU-stack, "", @progbits
