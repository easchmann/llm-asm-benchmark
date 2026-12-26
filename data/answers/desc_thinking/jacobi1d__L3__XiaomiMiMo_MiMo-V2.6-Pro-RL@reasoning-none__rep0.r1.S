/*
 * jacobi1d(tsteps, n, A, B)
 *   System V AMD64 ABI
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Repeat tsteps times:
 *   for i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   for i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 */
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12          # tsteps
	mov	%rsi, %r13          # n
	mov	%rdx, %r14          # A
	mov	%rcx, %r15          # B

	test	%r12, %r12
	jle	.epilogue

	lea	-2(%r13), %rbx      # rbx = n-2 = last interior index

	movsd	.LC0(%rip), %xmm4
	unpcklpd	%xmm4, %xmm4    # xmm4 = [1/3, 1/3]

.step_loop:
	# ---- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2 ----
	mov	$1, %rax
.vecB:
	lea	2(%rax), %rdx       # rdx = i+2
	cmp	%rbx, %rdx
	ja	.scalBloop

	movupd	-8(%r14, %rax, 8), %xmm0   # [A[i-1], A[i]]
	movupd	0(%r14, %rax, 8), %xmm1    # [A[i],   A[i+1]]
	movupd	8(%r14, %rax, 8), %xmm2    # [A[i+1], A[i+2]]
	addpd	%xmm1, %xmm0
	addpd	%xmm2, %xmm0
	mulpd	%xmm4, %xmm0
	movupd	%xmm0, (%r15, %rax, 8)     # B[i], B[i+1]
	add	$2, %rax
	jmp	.vecB

.scalBloop:
	cmp	%rbx, %rax
	ja	.scalAsetup

	movsd	-8(%r14, %rax, 8), %xmm0
	addsd	0(%r14, %rax, 8), %xmm0
	addsd	8(%r14, %rax, 8), %xmm0
	mulsd	%xmm4, %xmm0
	movsd	%xmm0, 0(%r15, %rax, 8)
	inc	%rax
	jmp	.scalBloop

.scalAsetup:
	# ---- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2 ----
	mov	$1, %rax
.vecA:
	lea	2(%rax), %rdx
	cmp	%rbx, %rdx
	ja	.scalAloop

	movupd	-8(%r15, %rax, 8), %xmm0
	movupd	0(%r15, %rax, 8), %xmm1
	movupd	8(%r15, %rax, 8), %xmm2
	addpd	%xmm1, %xmm0
	addpd	%xmm2, %xmm0
	mulpd	%xmm4, %xmm0
	movupd	%xmm0, (%r14, %rax, 8)
	add	$2, %rax
	jmp	.vecA

.scalAloop:
	cmp	%rbx, %rax
	ja	.next_step

	movsd	-8(%r15, %rax, 8), %xmm0
	addsd	0(%r15, %rax, 8), %xmm0
	addsd	8(%r15, %rax, 8), %xmm0
	mulsd	%xmm4, %xmm0
	movsd	%xmm0, 0(%r14, %rax, 8)
	inc	%rax
	jmp	.scalAloop

.next_step:
	dec	%r12
	jg	.step_loop

.epilogue:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.section	.rodata
	.align	8
.LC0:
	.double	0.333333333333333314829616256247
