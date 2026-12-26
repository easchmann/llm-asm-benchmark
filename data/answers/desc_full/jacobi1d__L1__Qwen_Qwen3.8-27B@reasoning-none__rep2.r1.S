	.file	"jacobi1d.s"
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)

jacobi1d:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12, rdx		# r12 = A
	mov	r13, rcx		# r13 = B
	mov	r14, rdi		# r14 = tsteps
	mov	r15, rsi		# r15 = n

	movsd	%xmm0, .LC0	# 1/3

	cmp	r14, 1
	jb	.Lend

.Louter:
	# Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1 to n-2
	mov	rax, r15
	sub	rax, 2
	jb	.Lp1done		# if n-2 <= 0, skip

	mov	rbx, 1
	mov	rcx, r15
	sub	rcx, 3		# last i = n-2, so loop while i <= n-2, i.e., i < n-1

.Lp1loop:
	# A[i-1] = 8*(i-1) = 8*i - 8
	# A[i]   = 8*i
	# A[i+1] = 8*i + 8
	# B[i]   = 8*i
	mov	rax, rbx
	movsxd	rsi, rax
	shl	rsi, 3

	movsd	%xmm1, -8(r12, rsi)
	addsd	%xmm1, (r12, rsi)
	addsd	%xmm1, 8(r12, rsi)
	mulsd	%xmm1, %xmm0
	movsd	%xmm1, (r13, rsi)

	inc	rbx
	cmp	rbx, rcx
	jne	.Lp1loop

.Lp1done:
	# Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1 to n-2
	mov	rax, r15
	sub	rax, 2
	jb	.Lp2done

	mov	rbx, 1
	mov	rcx, r15
	sub	rcx, 3

.Lp2loop:
	mov	rax, rbx
	movsxd	rsi, rax
	shl	rsi, 3

	movsd	%xmm1, -8(r13, rsi)
	addsd	%xmm1, (r13, rsi)
	addsd	%xmm1, 8(r13, rsi)
	mulsd	%xmm1, %xmm0
	movsd	%xmm1, (r12, rsi)

	inc	rbx
	cmp	rbx, rcx
	jne	.Lp2loop

.Lp2done:
	dec	r14
	jge	.Louter

.Lend:
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

.LC0:
	.dq	0x3FEEEEEEEEDC8

	.size	jacobi1d, .-jacobi1d
	.section	.note.GNU-stack,"",@progbits
