	.text
	.globl	spark_flattening
	.type	spark_flattening, @function

spark_flattening:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp

	mov	%rdi, %r15		# n
	mov	%rsi, %r12		# q
	mov	%rdx, %r13		# flat

	test	%r15, %r15
	jle	.Ldone

	xor	%r14, %r14		# i = 0

.Lloop_i:
	cmp	%r15, %r14
	jge	.Ldone

	movsd	.Lone(%rip), %xmm13	# m = 1.0

	# ---------- j = i-1 ----------
	mov	%r14, %rax
	sub	$1, %rax

	# d1 = |p[j+1] - p[j-1]|
	lea	4(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm0	# p[j+1]

	lea	2(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm1	# p[j-1]

	subsd	%xmm1, %xmm0
	andpd	.Labsmask(%rip), %xmm0
	movsd	%xmm0, %xmm14		# save d1

	# d2 = |p[j+2] - p[j-2]|
	lea	5(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm2	# p[j+2]

	lea	1(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm3	# p[j-2]

	subsd	%xmm3, %xmm2
	andpd	.Labsmask(%rip), %xmm2	# d2

	movsd	.Lsmall(%rip), %xmm4
	maxsd	%xmm4, %xmm2

	# beta = d1 / max(d2, small)
	movsd	%xmm14, %xmm0
	divsd	%xmm2, %xmm0		# beta

	# gamma[j], p[j]
	lea	3(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$5, %rcx
	movsd	(%r12,%rcx,8), %xmm5	# gamma[j]

	lea	3(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm6	# p[j]

	# z = d1 / (gamma[j] * p[j])
	mulsd	%xmm6, %xmm5
	movsd	%xmm14, %xmm7
	divsd	%xmm5, %xmm7		# z

	# f1 = clamp((0.85 - beta) / 0.10, 0, 1)
	movsd	.Lc085(%rip), %xmm9
	subsd	%xmm0, %xmm9
	movsd	.Lc010(%rip), %xmm10
	divsd	%xmm10, %xmm9
	xorpd	%xmm4, %xmm4
	maxsd	%xmm4, %xmm9
	movsd	.Lone(%rip), %xmm4
	minsd	%xmm4, %xmm9		# f1

	# u[j+1], u[j-1]
	lea	4(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$1, %rcx
	movsd	(%r12,%rcx,8), %xmm0	# u[j+1]

	lea	2(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$1, %rcx
	movsd	(%r12,%rcx,8), %xmm1	# u[j-1]

	ucomisd	%xmm1, %xmm0
	jae	.Lskip_im1

	# diverging case
	movsd	.Lc075(%rip), %xmm2
	subsd	%xmm7, %xmm2
	movsd	.Lc050(%rip), %xmm3
	divsd	%xmm3, %xmm2
	xorpd	%xmm4, %xmm4
	maxsd	%xmm4, %xmm2
	movsd	.Lone(%rip), %xmm4
	minsd	%xmm4, %xmm2
	maxsd	%xmm2, %xmm9
	jmp	.Lupdate_im1
.Lskip_im1:
	movsd	.Lone(%rip), %xmm9
.Lupdate_im1:
	minsd	%xmm9, %xmm13

	# ---------- j = i ----------
	mov	%r14, %rax

	lea	4(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm0	# p[j+1]

	lea	2(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm1	# p[j-1]

	subsd	%xmm1, %xmm0
	andpd	.Labsmask(%rip), %xmm0
	movsd	%xmm0, %xmm14		# save d1

	lea	5(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm2	# p[j+2]

	lea	1(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm3	# p[j-2]

	subsd	%xmm3, %xmm2
	andpd	.Labsmask(%rip), %xmm2	# d2

	movsd	.Lsmall(%rip), %xmm4
	maxsd	%xmm4, %xmm2

	movsd	%xmm14, %xmm0
	divsd	%xmm2, %xmm0		# beta

	lea	3(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$5, %rcx
	movsd	(%r12,%rcx,8), %xmm5	# gamma[j]

	lea	3(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm6	# p[j]

	mulsd	%xmm6, %xmm5
	movsd	%xmm14, %xmm7
	divsd	%xmm5, %xmm7		# z

	movsd	.Lc085(%rip), %xmm9
	subsd	%xmm0, %xmm9
	movsd	.Lc010(%rip), %xmm10
	divsd	%xmm10, %xmm9
	xorpd	%xmm4, %xmm4
	maxsd	%xmm4, %xmm9
	movsd	.Lone(%rip), %xmm4
	minsd	%xmm4, %xmm9		# f1

	lea	4(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$1, %rcx
	movsd	(%r12,%rcx,8), %xmm0	# u[j+1]

	lea	2(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$1, %rcx
	movsd	(%r12,%rcx,8), %xmm1	# u[j-1]

	ucomisd	%xmm1, %xmm0
	jae	.Lskip_i

	movsd	.Lc075(%rip), %xmm2
	subsd	%xmm7, %xmm2
	movsd	.Lc050(%rip), %xmm3
	divsd	%xmm3, %xmm2
	xorpd	%xmm4, %xmm4
	maxsd	%xmm4, %xmm2
	movsd	.Lone(%rip), %xmm4
	minsd	%xmm4, %xmm2
	maxsd	%xmm2, %xmm9
	jmp	.Lupdate_i
.Lskip_i:
	movsd	.Lone(%rip), %xmm9
.Lupdate_i:
	minsd	%xmm9, %xmm13

	# ---------- j = i+1 ----------
	mov	%r14, %rax
	add	$1, %rax

	lea	4(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm0	# p[j+1]

	lea	2(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm1	# p[j-1]

	subsd	%xmm1, %xmm0
	andpd	.Labsmask(%rip), %xmm0
	movsd	%xmm0, %xmm14		# save d1

	lea	5(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm2	# p[j+2]

	lea	1(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm3	# p[j-2]

	subsd	%xmm3, %xmm2
	andpd	.Labsmask(%rip), %xmm2	# d2

	movsd	.Lsmall(%rip), %xmm4
	maxsd	%xmm4, %xmm2

	movsd	%xmm14, %xmm0
	divsd	%xmm2, %xmm0		# beta

	lea	3(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$5, %rcx
	movsd	(%r12,%rcx,8), %xmm5	# gamma[j]

	lea	3(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$4, %rcx
	movsd	(%r12,%rcx,8), %xmm6	# p[j]

	mulsd	%xmm6, %xmm5
	movsd	%xmm14, %xmm7
	divsd	%xmm5, %xmm7		# z

	movsd	.Lc085(%rip), %xmm9
	subsd	%xmm0, %xmm9
	movsd	.Lc010(%rip), %xmm10
	divsd	%xmm10, %xmm9
	xorpd	%xmm4, %xmm4
	maxsd	%xmm4, %xmm9
	movsd	.Lone(%rip), %xmm4
	minsd	%xmm4, %xmm9		# f1

	lea	4(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$1, %rcx
	movsd	(%r12,%rcx,8), %xmm0	# u[j+1]

	lea	2(%rax), %rcx
	imul	$7, %rcx, %rcx
	add	$1, %rcx
	movsd	(%r12,%rcx,8), %xmm1	# u[j-1]

	ucomisd	%xmm1, %xmm0
	jae	.Lskip_ip1

	movsd	.Lc075(%rip), %xmm2
	subsd	%xmm7, %xmm2
	movsd	.Lc050(%rip), %xmm3
	divsd	%xmm3, %xmm2
	xorpd	%xmm4, %xmm4
	maxsd	%xmm4, %xmm2
	movsd	.Lone(%rip), %xmm4
	minsd	%xmm4, %xmm2
	maxsd	%xmm2, %xmm9
	jmp	.Lupdate_ip1
.Lskip_ip1:
	movsd	.Lone(%rip), %xmm9
.Lupdate_ip1:
	minsd	%xmm9, %xmm13

	# Store m to flat[i]
	movsd	%xmm13, (%r13,%r14,8)

	inc	%r14
	jmp	.Lloop_i

.Ldone:
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.section .rodata
.Labsmask:	.quad	0x7fffffffffffffff, 0
.Lone:		.double	1.0
.Lsmall:	.double	1e-99
.Lc085:		.double	0.85
.Lc010:		.double	0.10
.Lc075:		.double	0.75
.Lc050:		.double	0.50
	.text
	.size	spark_flattening, .-spark_flattening
