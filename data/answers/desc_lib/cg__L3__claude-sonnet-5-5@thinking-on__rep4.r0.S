	.text
	.globl cg
	.type cg, @function

# stencil: rdi=u, rsi=out, rdx=nx, rcx=ny, r8=nz
# clobbers rax, rbx, rdi, rsi, r9-r13, xmm0, xmm7
stencil:
	mov	$6, %eax
	cvtsi2sd %rax, %xmm7
	mov	%rcx, %r9
	imul	%r8, %r9
	lea	(,%r8,8), %r12		# nz*8 bytes
	lea	(,%r9,8), %r13		# plane*8 bytes
	xor	%r10, %r10
.Li:
	xor	%r11, %r11
.Lj:
	xor	%rax, %rax
.Lk:
	movsd	(%rdi), %xmm0
	mulsd	%xmm7, %xmm0
	test	%rax, %rax
	jz	1f
	subsd	-8(%rdi), %xmm0
1:
	lea	1(%rax), %rbx
	cmp	%r8, %rbx
	jae	2f
	subsd	8(%rdi), %xmm0
2:
	test	%r11, %r11
	jz	3f
	mov	%rdi, %rbx
	sub	%r12, %rbx
	subsd	(%rbx), %xmm0
3:
	lea	1(%r11), %rbx
	cmp	%rcx, %rbx
	jae	4f
	mov	%rdi, %rbx
	add	%r12, %rbx
	subsd	(%rbx), %xmm0
4:
	test	%r10, %r10
	jz	5f
	mov	%rdi, %rbx
	sub	%r13, %rbx
	subsd	(%rbx), %xmm0
5:
	lea	1(%r10), %rbx
	cmp	%rdx, %rbx
	jae	6f
	mov	%rdi, %rbx
	add	%r13, %rbx
	subsd	(%rbx), %xmm0
6:
	movsd	%xmm0, (%rsi)
	add	$8, %rdi
	add	$8, %rsi
	inc	%rax
	cmp	%r8, %rax
	jb	.Lk
	inc	%r11
	cmp	%rcx, %r11
	jb	.Lj
	inc	%r10
	cmp	%rdx, %r10
	jb	.Li
	ret

cg:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$88, %rsp
	mov	%rdi, 0(%rsp)
	mov	%rsi, 8(%rsp)
	mov	%rdx, 16(%rsp)
	mov	%rcx, 24(%rsp)
	mov	%r8, 32(%rsp)
	mov	%r9, 40(%rsp)
	mov	144(%rsp), %rax		# work
	mov	%rdi, %r10
	imul	%rsi, %r10
	imul	%rdx, %r10
	mov	%r10, 72(%rsp)		# N
	mov	%rax, 48(%rsp)		# r
	lea	(,%r10,8), %r11
	add	%r11, %rax
	mov	%rax, 56(%rsp)		# p
	add	%r11, %rax
	mov	%rax, 64(%rsp)		# Ap

	# Ap = A x
	mov	40(%rsp), %rdi
	mov	64(%rsp), %rsi
	mov	0(%rsp), %rdx
	mov	8(%rsp), %rcx
	mov	16(%rsp), %r8
	call	stencil

	mov	32(%rsp), %rbx
	mov	48(%rsp), %rbp
	mov	56(%rsp), %r12
	mov	64(%rsp), %r13
	mov	72(%rsp), %r14
	xorps	%xmm6, %xmm6
	xor	%rcx, %rcx
.Linit:
	movsd	(%rbx,%rcx,8), %xmm0
	subsd	(%r13,%rcx,8), %xmm0
	movsd	%xmm0, (%rbp,%rcx,8)
	movsd	%xmm0, (%r12,%rcx,8)
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm6
	inc	%rcx
	cmp	%r14, %rcx
	jb	.Linit

	mov	24(%rsp), %r15
.Ltop:
	test	%r15, %r15
	jle	.Ldone
	mov	56(%rsp), %rdi
	mov	64(%rsp), %rsi
	mov	0(%rsp), %rdx
	mov	8(%rsp), %rcx
	mov	16(%rsp), %r8
	call	stencil

	mov	40(%rsp), %rbx
	mov	48(%rsp), %rbp
	mov	56(%rsp), %r12
	mov	64(%rsp), %r13
	xorps	%xmm2, %xmm2
	xor	%rcx, %rcx
.Ldot:
	movsd	(%r12,%rcx,8), %xmm0
	mulsd	(%r13,%rcx,8), %xmm0
	addsd	%xmm0, %xmm2
	inc	%rcx
	cmp	%r14, %rcx
	jb	.Ldot

	movapd	%xmm6, %xmm3
	divsd	%xmm2, %xmm3		# alpha
	xorps	%xmm4, %xmm4
	xor	%rcx, %rcx
.Lupd:
	movsd	(%r12,%rcx,8), %xmm0
	mulsd	%xmm3, %xmm0
	addsd	(%rbx,%rcx,8), %xmm0
	movsd	%xmm0, (%rbx,%rcx,8)
	movsd	(%r13,%rcx,8), %xmm1
	mulsd	%xmm3, %xmm1
	movsd	(%rbp,%rcx,8), %xmm0
	subsd	%xmm1, %xmm0
	movsd	%xmm0, (%rbp,%rcx,8)
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm4
	inc	%rcx
	cmp	%r14, %rcx
	jb	.Lupd

	movapd	%xmm4, %xmm5
	divsd	%xmm6, %xmm5		# beta
	xor	%rcx, %rcx
.Lp:
	movsd	(%r12,%rcx,8), %xmm0
	mulsd	%xmm5, %xmm0
	addsd	(%rbp,%rcx,8), %xmm0
	movsd	%xmm0, (%r12,%rcx,8)
	inc	%rcx
	cmp	%r14, %rcx
	jb	.Lp

	movapd	%xmm4, %xmm6
	dec	%r15
	jmp	.Ltop
.Ldone:
	movapd	%xmm6, %xmm0
	add	$88, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size cg, .-cg
	.section .note.GNU-stack,"",@progbits
