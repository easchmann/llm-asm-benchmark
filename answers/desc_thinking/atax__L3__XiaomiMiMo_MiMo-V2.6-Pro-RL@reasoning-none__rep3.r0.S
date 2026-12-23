	.text
	.globl	atax
	.type	atax, @function
atax:
	#
	# void atax(long m, long n, const double *A, const double *x,
	#           double *y, double *tmp)
	#
	# System V: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	#
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r10               # r10 = m
	mov	%rsi, %r11               # r11 = n
	mov	%rdx, %r13               # r13 = A
	mov	%rcx, %r14               # r14 = x
	mov	%r8,  %r12               # r12 = y
	mov	%r9,  %rbx               # rbx = tmp

	# ================= First pass =================
	# tmp[i] = sum_j A[i][j] * x[j]
	xor	%ebp, %ebp               # i = 0
	mov	%r13, %r15               # r15 = &A[i][0]

.Lrow:
	mov	%r15, %rdi               # rdi = &A[i][0]
	mov	%r14, %rsi               # rsi = x
	xorpd	%xmm6, %xmm6           # acc low
	xorpd	%xmm7, %xmm7           # acc high

	mov	%r11, %rcx               # n
	mov	%rcx, %rdx
	shr	$3, %rdx                 # count of 8-element chunks
	and	$7, %ecx                 # remainder

	test	%rdx, %rdx
	je	.Lr_rest

.Lr_8:
	movupd	(%rdi), %xmm0
	movupd	16(%rdi), %xmm1
	mulpd	(%rsi), %xmm0
	mulpd	16(%rsi), %xmm1
	addpd	%xmm0, %xmm7
	addpd	%xmm1, %xmm6

	movupd	32(%rdi), %xmm2
	movupd	48(%rdi), %xmm3
	mulpd	32(%rsi), %xmm2
	mulpd	48(%rsi), %xmm3
	addpd	%xmm2, %xmm7
	addpd	%xmm3, %xmm6

	add	$64, %rdi
	add	$64, %rsi
	dec	%rdx
	jnz	.Lr_8

.Lr_rest:
	test	%ecx, %ecx
	je	.Lr_red

.Lr_1:
	movsd	(%rdi), %xmm0
	mulsd	(%rsi), %xmm0
	addsd	%xmm0, %xmm6
	add	$8, %rdi
	add	$8, %rsi
	dec	%ecx
	jnz	.Lr_1

.Lr_red:
	addpd	%xmm7, %xmm6
	movapd	%xmm6, %xmm0
	unpckhpd %xmm6, %xmm0
	addsd	%xmm0, %xmm6

	movsd	%xmm6, (%rbx)
	add	$8, %rbx                 # tmp[i] stored

	# advance row pointer: r15 += n*8
	mov	%r11, %rax
	shl	$3, %rax
	add	%rax, %r15

	inc	%ebp
	cmp	%r10, %rbp
	jl	.Lrow

	# ================= Second pass =================
	# y[j] = sum_i tmp[i] * A[i][j]
	# Recompute tmp base: rbx currently points just past tmp[m-1]
	mov	%r10, %rax
	shl	$3, %rax
	sub	%rax, %rbx               # rbx = tmp base again

	xor	%eax, %eax               # j = 0

.Lcol:
	# accumulate y[j]
	mov	%rbx, %rdi               # rdi = tmp base (i-th elements)
	# rsi = &A[i][j] walking down rows: use stride n*8
	lea	(%r13,%rax), %rsi        # rsi = &A[0][j]

	mov	%r11, %r8_placeholder    # (unused)
	xorpd	%xmm6, %xmm6
	xorpd	%xmm7, %xmm7

	mov	%r10, %rcx
	mov	%rcx, %rdx
	shr	$3, %rdx
	and	$7, %ecx

	test	%rdx, %rdx
	je	.Lc_rest

.Lc_8:
	# process 8 rows, j-th element each
	movsd	(%rdi), %xmm0
	mulsd	(%rsi), %xmm1
	# error: %xmm1 not loaded; use %xmm0 style:

	int3
