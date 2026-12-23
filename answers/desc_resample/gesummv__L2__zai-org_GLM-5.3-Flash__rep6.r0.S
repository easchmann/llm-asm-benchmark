# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Computes y = alpha * A * x + beta * B * x.
# For each row i, performs vectorized dot products of the A and B rows
# with x (4 doubles per iteration with FMA), and a scalar loop for the
# tail elements. tmp[i] is written as the intermediate alpha*(A*x)[i].

	.text
	.globl gesummv
	.type  gesummv, @function
gesummv:
	# Prologue: save callee-saved registers
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14

	# Load arguments
	# rdi = n, xmm0 = alpha, xmm1 = beta, rdx = A, rcx = B,
	# r8  = tmp, r9 = x, y = first stack argument
	mov	40(%rsp), %r14		# r14 = y
	mov	%r9,  %r12		# r12 = x
	mov	%r8,  %r13		# r13 = tmp
	mov	%rdx, %rbx		# rbx = current row of A
	mov	%rcx, %rbp		# rbp = current row of B
	xor	%r10d, %r10d		# r10 = i = 0

.Lrow_loop:
	# Zero accumulators for this row
	vxorpd	%xmm6, %xmm6, %xmm6	# accumulator for A-row dot product
	vxorpd	%xmm7, %xmm7, %xmm7	# accumulator for B-row dot product

	xor	%ecx, %ecx		# rcx = j (element index)

.Lvec:
	lea	4(%rcx), %rax
	cmp	%rax, %rdi
	jl	.Ltail			# fewer than 4 elements remain

	vmovupd	(%rbx,%rcx,8), %ymm2	# A[i][j..j+3]
	vmovupd	(%r12,%rcx,8), %ymm3	# x[j..j+3]
	vmovupd	(%rbp,%rcx,8), %ymm4	# B[i][j..j+3]
	vfmadd231pd %ymm3, %ymm2, %ymm6	# accA += A * x
	vfmadd231pd %ymm3, %ymm4, %ymm7	# accB += B * x
	add	$4, %rcx
	jmp	.Lvec

.Ltail:
	cmp	%rcx, %rdi
	jle	.Lhsum			# no remaining elements

.Ltail_loop:
	movsd	(%rbx,%rcx,8), %xmm2	# A[i][j]
	mulsd	%xmm3, %xmm2		# xmm3 still holds x[j] from load below;
					# load order: x loaded before use
	movsd	(%r12,%rcx,8), %xmm3	# x[j]
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm6		# accA += A[i][j] * x[j]
	movsd	(%rbp,%rcx,8), %xmm2	# B[i][j]
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm7		# accB += B[i][j] * x[j]
	inc	%rcx
	cmp	%rcx, %rdi
	jg	.Ltail_loop

.Lhsum:
	# Horizontal sum of accA (vector part + scalar tail in low lane)
	vextractf128 $1, %ymm6, %xmm2
	addpd	%xmm6, %xmm2		# [a0+a2, a1+a3]
	haddpd	%xmm2, %xmm2		# low lane = sumA
	# Horizontal sum of accB
	vextractf128 $1, %ymm7, %xmm3
	addpd	%xmm7, %xmm3
	haddpd	%xmm3, %xmm3		# low lane = sumB

	# tmp[i] and y[i]
	mulsd	%xmm0, %xmm2		# alpha * sumA
	mulsd	%xmm1, %xmm3		# beta * sumB
	addsd	%xmm3, %xmm2		# alpha*sumA + beta*sumB
	movsd	%xmm2, (%r13)		# tmp[i]
	movsd	%xmm2, (%r14)		# y[i]

	# Advance pointers: next rows of A and B, next elements of tmp and y
	lea	(%rbx,%rdi,8), %rbx
	lea	(%rbp,%rdi,8), %rbp
	add	$8, %r13
	add	$8, %r14

	inc	%r10
	cmp	%rdi, %r10
	jl	.Lrow_loop

	# Epilogue
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	gesummv, .-gesummv
