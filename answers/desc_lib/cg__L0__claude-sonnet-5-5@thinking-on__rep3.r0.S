	.text
	.globl	cg
	.type	cg, @function

# Frame slots (relative to %rsp after prologue):
#  0 nx, 8 ny, 16 nz, 24 iters, 32 b, 40 x, 48 r, 56 p, 64 q,
#  72 n, 80 rr, 88 alpha, 96 ny*nz

.macro APPLY uoff, voff
	mov	\uoff(%rsp), %r9
	mov	\voff(%rsp), %r10
	mov	0(%rsp), %r13
	mov	8(%rsp), %r14
	mov	16(%rsp), %r15
	mov	96(%rsp), %rcx
	mov	$6, %eax
	cvtsi2sd %eax, %xmm7
	xor	%r11d, %r11d
	xor	%ebx, %ebx
.Li_\@:
	xor	%ebp, %ebp
.Lj_\@:
	xor	%r12d, %r12d
.Lk_\@:
	movsd	(%r9,%r11,8), %xmm0
	mulsd	%xmm7, %xmm0
	test	%rbx, %rbx
	jz	.La_\@
	mov	%r11, %rax
	sub	%rcx, %rax
	subsd	(%r9,%rax,8), %xmm0
.La_\@:
	lea	1(%rbx), %rax
	cmp	%r13, %rax
	jge	.Lb_\@
	mov	%r11, %rax
	add	%rcx, %rax
	subsd	(%r9,%rax,8), %xmm0
.Lb_\@:
	test	%rbp, %rbp
	jz	.Lc_\@
	mov	%r11, %rax
	sub	%r15, %rax
	subsd	(%r9,%rax,8), %xmm0
.Lc_\@:
	lea	1(%rbp), %rax
	cmp	%r14, %rax
	jge	.Ld_\@
	mov	%r11, %rax
	add	%r15, %rax
	subsd	(%r9,%rax,8), %xmm0
.Ld_\@:
	test	%r12, %r12
	jz	.Le_\@
	subsd	-8(%r9,%r11,8), %xmm0
.Le_\@:
	lea	1(%r12), %rax
	cmp	%r15, %rax
	jge	.Lf_\@
	subsd	8(%r9,%r11,8), %xmm0
.Lf_\@:
	movsd	%xmm0, (%r10,%r11,8)
	inc	%r11
	inc	%r12
	cmp	%r15, %r12
	jl	.Lk_\@
	inc	%rbp
	cmp	%r14, %rbp
	jl	.Lj_\@
	inc	%rbx
	cmp	%r13, %rbx
	jl	.Li_\@
.endm

cg:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	56(%rsp), %rax		# work
	sub	$104, %rsp
	mov	%rdi, 0(%rsp)
	mov	%rsi, 8(%rsp)
	mov	%rdx, 16(%rsp)
	mov	%rcx, 24(%rsp)
	mov	%r8, 32(%rsp)
	mov	%r9, 40(%rsp)
	mov	%rsi, %rcx
	imul	%rdx, %rcx
	mov	%rcx, 96(%rsp)		# ny*nz
	imul	%rdi, %rcx		# n
	mov	%rcx, 72(%rsp)
	mov	%rax, 48(%rsp)		# r
	lea	(%rax,%rcx,8), %rdx
	mov	%rdx, 56(%rsp)		# p
	lea	(%rdx,%rcx,8), %rdx
	mov	%rdx, 64(%rsp)		# q

	APPLY	40, 64			# q = A x

	mov	72(%rsp), %rax
	mov	32(%rsp), %r8
	mov	48(%rsp), %rsi
	mov	56(%rsp), %rdi
	mov	64(%rsp), %rdx
	xorpd	%xmm1, %xmm1
	xor	%ecx, %ecx
1:
	movsd	(%r8,%rcx,8), %xmm0
	subsd	(%rdx,%rcx,8), %xmm0
	movsd	%xmm0, (%rsi,%rcx,8)
	movsd	%xmm0, (%rdi,%rcx,8)
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm1
	inc	%rcx
	cmp	%rax, %rcx
	jl	1b
	movsd	%xmm1, 80(%rsp)

.Lmain:
	cmpq	$0, 24(%rsp)
	jle	.Ldone

	APPLY	56, 64			# q = A p

	mov	72(%rsp), %rax
	mov	40(%rsp), %r9
	mov	48(%rsp), %rsi
	mov	56(%rsp), %rdi
	mov	64(%rsp), %rdx
	xorpd	%xmm1, %xmm1
	xor	%ecx, %ecx
2:
	movsd	(%rdi,%rcx,8), %xmm0
	mulsd	(%rdx,%rcx,8), %xmm0
	addsd	%xmm0, %xmm1
	inc	%rcx
	cmp	%rax, %rcx
	jl	2b
	movsd	80(%rsp), %xmm2
	divsd	%xmm1, %xmm2		# alpha
	movsd	%xmm2, 88(%rsp)
	xorpd	%xmm1, %xmm1
	xor	%ecx, %ecx
3:
	movsd	(%rdi,%rcx,8), %xmm0
	mulsd	%xmm2, %xmm0
	addsd	(%r9,%rcx,8), %xmm0
	movsd	%xmm0, (%r9,%rcx,8)
	movsd	(%rdx,%rcx,8), %xmm0
	mulsd	%xmm2, %xmm0
	movsd	(%rsi,%rcx,8), %xmm3
	subsd	%xmm0, %xmm3
	movsd	%xmm3, (%rsi,%rcx,8)
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm1
	inc	%rcx
	cmp	%rax, %rcx
	jl	3b
	movsd	80(%rsp), %xmm4
	movaps	%xmm1, %xmm5
	divsd	%xmm4, %xmm5		# beta
	movsd	%xmm1, 80(%rsp)
	xor	%ecx, %ecx
4:
	movsd	(%rdi,%rcx,8), %xmm0
	mulsd	%xmm5, %xmm0
	addsd	(%rsi,%rcx,8), %xmm0
	movsd	%xmm0, (%rdi,%rcx,8)
	inc	%rcx
	cmp	%rax, %rcx
	jl	4b
	decq	24(%rsp)
	jmp	.Lmain

.Ldone:
	movsd	80(%rsp), %xmm0
	add	$104, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	cg, .-cg
	.section	.note.GNU-stack,"",@progbits
