/*
 * jacobi1d(tsteps, n, A, B)
 *   System V AMD64 ABI
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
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

	# Keep mmx/xmm aligned
	sub	$8, %rsp # ensure 16-byte align after pushes

	mov	%rdi, %r12          # r12 = tsteps (kept for whole loop)
	mov	%rsi, %r13          # r13 = n
	mov	%rdx, %r14          # r14 = A
	mov	%rcx, %r15          # r15 = B

	test	%r12, %r12
	jle	.epilogue

	mov	%r13, %rbx
	sub	$2, %rbx            # rbx = n - 2
	shl	$2, %rbx            # rbx = 4 * (n - 2)   (vector byte-offset limit)

	movsd	.LC0(%rip), %xmm4
	punpcklqdq	%xmm4, %xmm4    # xmm4 = 1/3 (both lanes)

.step_loop:
	cmp	$8, %rbx
	jb	.tail_start

	mov	$4, %rax            # byte offset = 4  (element index 1)
	movapd	%xmm4, %xmm3        # scratch

.vecB:
	mov	%rax, %rsi
	sub	$4, %rsi
	mov	%rax, %rdi
	add	$4, %rdi
	movupd	(%r14, %rsi), %xmm0
	movupd	(%r14, %rax), %xmm1
	movupd	(%r14, %rdi), %xmm2
	addpd	%xmm1, %xmm0
	addpd	%xmm2, %xmm0
	mulpd	%xmm4, %xmm0
	movupd	%xmm0, (%r15, %rax)
	add	$8, %rax
	cmp	%rbx, %rax
	jb	.vecB

	mov	$4, %rax
.vecA:
	mov	%rax, %rsi
	sub	$4, %rsi
	mov	%rax, %rdi
	add	$4, %rdi
	movupd	(%r15, %rsi), %xmm0
	movupd	(%r15, %rax), %xmm1
	movupd	(%r15, %rdi), %xmm2
	addpd	%xmm1, %xmm0
	addpd	%xmm2, %xmm0
	mulpd	%xmm4, %xmm0
	movupd	%xmm0, (%r14, %rax)
	add	$8, %rax
	cmp	%rbx, %rax
	jb	.vecA

.tail_start:
	mov	%rbx, %rax
	sar	$2, %rax            # rax = element index where vector loop stopped
	mov	%r13, %rdx
	dec	%rdx                # rdx = n - 1

.scalB:
	cmp	%rdx, %rax
	jae	.scalA_setup
	movsd	-8(%r14,%rax,8), %xmm0
	addsd	0(%r14,%rax,8), %xmm0
	addsd	8(%r14,%rax,8), %xmm0
	mulsd	%xmm4, %xmm0
	movsd	%xmm0, 0(%r15,%rax,8)
	inc	%rax
	jmp	.scalB

.scalA_setup:
	mov	%rbx, %rax
	sar	$2, %rax
.scalA:
	cmp	%rdx, %rax
	jae	.next_step
	movsd	-8(%r15,%rax,8), %xmm0
	addsd	0(%r15,%rax,8), %xmm0
	addsd	8(%r15,%rax,8), %xmm0
	mulsd	%xmm4, %xmm0
	movsd	%xmm0, 0(%r14,%rax,8)
	inc	%rax
	jmp	.scalA

.next_step:
	dec	%r12
	jg	.step_loop

.epilogue:
	add	$8, %rsp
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
	.double	0.333333333333333333333333333333
