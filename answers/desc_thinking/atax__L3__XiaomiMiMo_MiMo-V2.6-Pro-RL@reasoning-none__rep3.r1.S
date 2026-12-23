	.text
	.globl	atax
	.type	atax, @function
atax:
	# Saved registers: rbp, rbx, r12-r15
	push	%rbp
	push	%rbx
	mov	%rdi, %rbp               # rbp = m
	mov	%rsi, %r11               # r11 = n
	mov	%rdx, %r12               # r12 = A
	mov	%rcx, %rdi               # rdi = x
	mov	%r8, %r14                # r14 = y
	mov	%r9, %r15                # r15 = tmp
	test	%rbp, %rbp
	jle	.Ldone

	mov	%r11, %rax
	shl	$3, %rax
	mov	%rax, %r13               # r13 = n*8 (row stride in bytes)

	# ---------------- Pass 1: tmp[i] = sum_j A[i][j] * x[j] ----------------
	xor	%r8d, %r8d               # i = 0
	mov	%r12, %r9                # r9 = &A[i][0] (row pointer)

.Lrow:
	mov	%r9, %r10
	xorpd	%xmm6, %xmm6
	xorpd	%xmm7, %xmm7

	mov	%r11, %rcx
	mov	%rcx, %rdx
	shr	$3, %rdx
	and	$7, %ecx

	test	%rdx, %rdx
	je	.Lr_rest

.Lr_8:
	movupd	(%r10), %xmm0
	movupd	16(%r10), %xmm1
	mulpd	(%rdi), %xmm0
	mulpd	16(%rdi), %xmm1
	addpd	%xmm0, %xmm7
	addpd	%xmm1, %xmm6

	movupd	32(%r10), %xmm2
	movupd	48(%r10), %xmm3
	mulpd	32(%rdi), %xmm2
	mulpd	48(%rdi), %xmm3
	addpd	%xmm2, %xmm7
	addpd	%xmm3, %xmm6

	add	$64, %r10
	add	$64, %rdi
	dec	%rdx
	jnz	.Lr_8

.Lr_rest:
	test	%ecx, %ecx
	je	.Lr_red

.Lr_1:
	movsd	(%r10), %xmm0
	mulsd	(%rdi), %xmm0
	addsd	%xmm0, %xmm6
	add	$8, %r10
	add	$8, %rdi
	dec	%ecx
	jnz	.Lr_1

.Lr_red:
	addpd	%xmm7, %xmm6
	movapd	%xmm6, %xmm0
	unpckhpd %xmm6, %xmm0
	addsd	%xmm0, %xmm6

	mov	%r11, %rax
	shl	$3, %rax
	sub	%rax, %rdi               # rewind x pointer for next row

	movsd	%xmm6, (%r15,%r8,8)     # tmp[i] = sum

	add	%r13, %r9                # advance to next row of A
	inc	%r8
	cmp	%rbp, %r8
	jl	.Lrow

	# ---------------- Pass 2: y[j] = sum_i tmp[i] * A[i][j] ----------------
	xor	%r8d, %r8d               # j = 0

.Lcol:
	mov	%r15, %r10               # r10 = &tmp[i]
	mov	%r12, %r9
	add	%r8, %r9
	add	%r8, %r9                 # r9 = &A[0][j]

	xorpd	%xmm6, %xmm6
	xorpd	%xmm7, %xmm7

	mov	%rbp, %rcx
	mov	%rcx, %rdx
	shr	$3, %rdx
	and	$7, %ecx

	test	%rdx, %rdx
	je	.Lc_rest

.Lc_8:
	# 8 scalar multiplies per chunk, 2 accumulators
	movsd	(%r10), %xmm0
	mulsd	(%r9), %xmm0
	addsd	%xmm0, %xmm6

	movsd	8(%r10), %xmm0
	mulsd	(%r9,%r13), %xmm0
	addsd	%xmm0, %xmm7

	lea	(%r9,%r13,2), %rax
	movsd	16(%r10), %xmm0
	mulsd	(%rax), %xmm0
	addsd	%xmm0, %xmm6

	movsd	24(%r10), %xmm0
	mulsd	(%rax,%r13), %xmm0
	addsd	%xmm0, %xmm7

	lea	(%rax,%r13,2), %rax
	movsd	32(%r10), %xmm0
	mulsd	(%rax), %xmm0
	addsd	%xmm0, %xmm6

	movsd	40(%r10), %xmm0
	mulsd	(%rax,%r13), %xmm0
	addsd	%xmm0, %xmm7

	lea	(%rax,%r13,2), %rax
	movsd	48(%r10), %xmm0
	mulsd	(%rax), %xmm0
	addsd	%xmm0, %xmm6

	movsd	56(%r10), %xmm0
	mulsd	(%rax,%r13), %xmm0
	addsd	%xmm0, %xmm7

	add	$64, %r10
	lea	(%rax,%r13,2), %r9      # next chunk of rows for this column
	dec	%rdx
	jnz	.Lc_8

.Lc_rest:
	test	%ecx, %ecx
	je	.Lc_red

.Lc_1:
	movsd	(%r10), %xmm0
	mulsd	(%r9), %xmm0
	addsd	%xmm0, %xmm6
	add	$8, %r10
	add	%r13, %r9
	dec	%ecx
	jnz	.Lc_1

.Lc_red:
	addsd	%xmm7, %xmm6
	movsd	%xmm6, (%r14,%r8,8)     # y[j] = sum

	inc	%r8
	cmp	%r11, %r8
	jl	.Lcol

.Ldone:
	pop	%rbx
	pop	%rbp
	ret
	.size	atax, .-atax
