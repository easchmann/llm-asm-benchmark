	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Register use:
#   r15 = time steps remaining
#   r14 = sweeps remaining in current time step (2)
#   r12 = current source matrix base, r13 = current destination base
#   r8  = row stride in bytes (n*8)
#   r9  = -(row stride in bytes)
#   rdx = n-2 (interior count; rows and columns)
#   rbx = source row i base, rbp = destination row i base
#   r10 = rows remaining, r11 = columns remaining
#   rsi = source pointer at (i, j), rdi = destination pointer at (i, j)
#   xmm7 = {0.2, 0.2}
#
# Each output is computed as 0.2 * (c + l + r + down + up), with the same
# left-to-right addition order as the C reference. Two columns are processed
# per iteration with SSE2 packed doubles, and a scalar step handles an odd
# remaining column.

jacobi2d:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r15		# tsteps
	mov	%rdx, %r12		# A
	mov	%rcx, %r13		# B
	lea	-2(%rsi), %rdx		# n-2
	lea	(,%rsi,8), %r8		# row stride in bytes
	mov	%r8, %r9
	neg	%r9			# -row stride
	movsd	c02(%rip), %xmm7
	unpcklpd	%xmm7, %xmm7	# broadcast 0.2

	test	%r15, %r15
	jle	.Lexit

.Ltloop:
	mov	$2, %r14		# two sweeps per time step: A->B, then B->A

.Lsweep:
	lea	(%r12,%r8), %rbx	# source row 1
	lea	(%r13,%r8), %rbp	# destination row 1
	mov	%rdx, %r10		# rows remaining = n-2

.Lrowloop:
	lea	8(%rbx), %rsi		# source at (i, 1)
	lea	8(%rbp), %rdi		# destination at (i, 1)
	mov	%rdx, %r11		# columns remaining = n-2
	cmp	$2, %r11
	jb	.Ltail

.Lvloop:
	movupd	(%rsi), %xmm0		# c
	movupd	-8(%rsi), %xmm1		# l
	addpd	%xmm1, %xmm0		# c + l
	movupd	8(%rsi), %xmm1		# r
	addpd	%xmm1, %xmm0		# + r
	movupd	(%rsi,%r8), %xmm1	# down (row i+1)
	addpd	%xmm1, %xmm0		# + down
	movupd	(%rsi,%r9), %xmm1	# up (row i-1)
	addpd	%xmm1, %xmm0		# + up
	mulpd	%xmm7, %xmm0		# 0.2 * sum
	movupd	%xmm0, (%rdi)

	add	$16, %rsi
	add	$16, %rdi
	sub	$2, %r11
	cmp	$2, %r11
	jae	.Lvloop

.Ltail:
	test	%r11, %r11
	jz	.Lrowend

	movsd	(%rsi), %xmm0
	addsd	-8(%rsi), %xmm0
	addsd	8(%rsi), %xmm0
	addsd	(%rsi,%r8), %xmm0
	addsd	(%rsi,%r9), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, (%rdi)

.Lrowend:
	add	%r8, %rbx
	add	%r8, %rbp
	dec	%r10
	jnz	.Lrowloop

	xchg	%r12, %r13		# swap roles of A and B
	dec	%r14
	jnz	.Lsweep

	dec	%r15
	jnz	.Ltloop

.Lexit:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align	8
c02:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
