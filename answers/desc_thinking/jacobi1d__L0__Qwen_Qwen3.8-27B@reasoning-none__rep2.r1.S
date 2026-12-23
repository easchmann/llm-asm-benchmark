	.file	"jacobi1d.s"
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# System V: rdi = tsteps, rsi = n, rdx = A, rcx = B

	# Save callee-saved registers
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r14		# r14 = tsteps
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r12		# r12 = A
	mov	%rcx, %r15		# r15 = B

	# If tsteps <= 0, return immediately
	cmp	$0, %r14
	jle	.Lend

	# Precompute 1.0/3.0
	movsd	.Ldivisor3(%rip), %xmm1

.Louter:
	# --- First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1..n-2 ---
	# Number of interior elements = n - 2
	mov	%r13, %rbx
	sub	$2, %rbx		# rbx = n - 2

	cmp	$0, %rbx
	jle	.Lsweep1_done

	mov	%r12, %rax		# rax = A base
	mov	%r15, %rcx		# rcx = B base (reuse rcx for pointer arithmetic)
	# Wait, we saved B in r15. Let me use different registers.
	# r12 = A, r15 = B
	# Use rax for A pointer, rcx for B pointer

	mov	$1, %r8		# r8 = current i

.Lsweep1:
	# Compute pointers using r8 (index)
	# A[i-1]: r12 + (r8-1)*8
	# A[i]:   r12 + r8*8
	# A[i+1]: r12 + (r8+1)*8
	# B[i]:   r15 + r8*8

	# A[i]
	lea	(%r12,%r8,8), %rax		# rax = &A[i]

	# A[i-1]
	movsd	-8(%rax), %xmm0		# xmm0 = A[i-1]

	# A[i]
	movsd	(%rax), %xmm2		# xmm2 = A[i]
	addsd	%xmm0, %xmm2		# xmm2 = A[i-1] + A[i]

	# A[i+1]
	movsd	8(%rax), %xmm0		# xmm0 = A[i+1]
	addsd	%xmm0, %xmm2		# xmm2 = sum

	# Divide by 3
	mulsd	%xmm1, %xmm2		# xmm2 = sum / 3.0

	# Store to B[i]
	lea	(%r15,%r8,8), %rax		# rax = &B[i]
	movsd	%xmm2, (%rax)

	inc	%r8
	cmp	%rbx, %r8		# Compare i with n-2
	jle	.Lsweep1

.Lsweep1_done:
	# --- Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1..n-2 ---
	# Read from B, write to A

	mov	%r13, %rbx
	sub	$2, %rbx		# rbx = n - 2

	cmp	$0, %rbx
	jle	.Lsweep2_done

	mov	$1, %r8		# r8 = current i

.Lsweep2:
	# B[i]
	lea	(%r15,%r8,8), %rax		# rax = &B[i]

	# B[i-1]
	movsd	-8(%rax), %xmm0		# xmm0 = B[i-1]

	# B[i]
	movsd	(%rax), %xmm2		# xmm2 = B[i]
	addsd	%xmm0, %xmm2		# xmm2 = B[i-1] + B[i]

	# B[i+1]
	movsd	8(%rax), %xmm0		# xmm0 = B[i+1]
	addsd	%xmm0, %xmm2		# xmm2 = sum

	# Divide by 3
	mulsd	%xmm1, %xmm2		# xmm2 = sum / 3.0

	# Store to A[i]
	lea	(%r12,%r8,8), %rax		# rax = &A[i]
	movsd	%xmm2, (%rax)

	inc	%r8
	cmp	%rbx, %r8		# Compare i with n-2
	jle	.Lsweep2

.Lsweep2_done:
	dec	%r14
	jg	.Louter

.Lend:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.rodata
.Ldivisor3:
	# 1.0/3.0 in double precision: 0x3FD5555555555555
	.quad	0x3FD5555555555555
	.size	.Ldivisor3, .-.Ldivisor3

	.ident	"GCC: (GNU) 12.0.0"
