.text
.globl heat3d

.Lc0125:
	.quad 0x3FC0000000000000
.Lsix:
	.quad 0x4018000000000000

heat3d:
	push	%rbp
	mov	%rsp, %rbp
	sub	$32, %rsp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r11
	push	%r8
	push	%r9
	push	%r10

	mov	%rdi, %r12		# tsteps
	mov	%rsi, %r13		# n
	mov	%rdx, %r14		# src
	mov	%rcx, %r15		# dst

	# Compute n2, 8n, 8n2, n-1 and store on stack
	mov	%r13, %rax
	imul	%r13, %rax
	mov	%rax, -8(%rbp)	# n2
	mov	%r13, %rax
	imul	$8, %rax
	mov	%rax, -16(%rbp)	# 8n
	mov	-8(%rbp), %rax
	imul	$8, %rax
	mov	%rax, -24(%rbp)	# 8n2
	mov	%r13, %rax
	dec	%rax
	mov	%rax, -28(%rbp)	# n-1

.Louter:
	cmp	$0, %r12
	jle	.Ldone

	mov	$1, %r8
.Li:
	mov	%r8, %rax
	mov	-8(%rbp), %rcx
	imul	%rcx, %rax		# rax = i*n2
	mov	$1, %r9
.Lj:
	mov	%r9, %rcx
	imul	%r13, %rcx		# rcx = j*n
	add	%rax, %rcx		# rcx = i*n2 + j*n
	mov	$1, %r10
.Lk:
	mov	%r10, %rax
	add	%rax, %rcx		# rcx = idx

	mov	%rcx, %rax
	imul	$8, %rax
	mov	%rax, %rsi		# rsi = 8*idx

	mov	%r14, %rdi
	movsd	(%rdi, %rsi, 1), %xmm0	# C

	mov	-24(%rbp), %rax	# 8n2
	sub	%rax, %rsi
	movsd	(%rdi, %rsi, 1), %xmm1	# i-
	add	%rax, %rsi

	add	%rax, %rsi
	movsd	(%rdi, %rsi, 1), %xmm2	# i+
	sub	%rax, %rsi

	mov	-16(%rbp), %rax	# 8n
	sub	%rax, %rsi
	movsd	(%rdi, %rsi, 1), %xmm3	# j-
	add	%rax, %rsi

	add	%rax, %rsi
	movsd	(%rdi, %rsi, 1), %xmm4	# j+
	sub	%rax, %rsi

	sub	$8, %rsi
	movsd	(%rdi, %rsi, 1), %xmm5	# k-
	add	$8, %rsi

	add	$8, %rsi
	movsd	(%rdi, %rsi, 1), %xmm6	# k+
	sub	$8, %rsi

	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm5, %xmm1
	addsd	%xmm6, %xmm1

	movsd	.Lsix(%rip), %xmm7
	mulsd	%xmm0, %xmm7
	subsd	%xmm7, %xmm1

	mulsd	.Lc0125(%rip), %xmm1
	addsd	%xmm0, %xmm1

	mov	%r15, %rdi
	movsd	%xmm1, (%rdi, %rsi, 1)

	inc	%r10
	mov	-28(%rbp), %rax
	cmp	%rax, %r10
	jge	.Lk_done
	jmp	.Lk
.Lk_done:
	inc	%r9
	mov	-28(%rbp), %rax
	cmp	%rax, %r9
	jge	.Lj_done
	jmp	.Lj
.Lj_done:
	inc	%r8
	mov	-28(%rbp), %rax
	cmp	%rax, %r8
	jge	.Li_done
	jmp	.Li
.Li_done:
	# Swap src/dst
	xchg	%r14, %r15
	dec	%r12
	jmp	.Louter

.Ldone:
	leave
	ret
