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
	# Pass 1
	mov	rax, r15
	sub	rax, 2
	jb	.Lp1done		# if n-2 <= 0

	# i = 1
	movapd	%xmm1, (r12)
	movapd	%xmm2, 8(r12)
	movapd	%xmm3, 16(r12)
	addsd	%xmm1, %xmm2
	addsd	%xmm1, %xmm3
	mulsd	%xmm1, %xmm0
	movapd	%xmm1, 8(r13)

	mov	rbx, 1
	dec	rax
	jbe	.Lp1done

.Lp1loop:
	# i = rbx + 1
	# A[i-1] = A[rbx], A[i] = A[rbx+1], A[i+1] = A[rbx+2]
	movapd	%xmm1, 8(r12, rbx)
	movapd	%xmm2, 16(r12, rbx)
	movapd	%xmm3, 24(r12, rbx)
	addsd	%xmm1, %xmm2
	addsd	%xmm1, %xmm3
	mulsd	%xmm1, %xmm0
	movapd	%xmm1, 8(r13, rbx)

	inc	rbx
	dec	rax
	jne	.Lp1loop

.Lp1done:
	# Pass 2
	mov	rax, r15
	sub	rax, 2
	jb	.Lp2done

	movapd	%xmm1, (r13)
	movapd	%xmm2, 8(r13)
	movapd	%xmm3, 16(r13)
	addsd	%xmm1, %xmm2
	addsd	%xmm1, %xmm3
	mulsd	%xmm1, %xmm0
	movapd	%xmm1, 8(r12)

	mov	rbx, 1
	dec	rax
	jbe	.Lp2done

.Lp2loop:
	movapd	%xmm1, 8(r13, rbx)
	movapd	%xmm2, 16(r13, rbx)
	movapd	%xmm3, 24(r13, rbx)
	addsd	%xmm1, %xmm2
	addsd	%xmm1, %xmm3
	mulsd	%xmm1, %xmm0
	movapd	%xmm1, 8(r12, rbx)

	inc	rbx
	dec	rax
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
	.dq	0x3FEEEEEEEEEEDC8

	.size	jacobi1d, .-jacobi1d
	.section	.note.GNU-stack,"",@progbits
