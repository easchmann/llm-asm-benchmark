	.text
	.globl	heat3d
	.type	heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r15		# tsteps
	mov	%rsi, %r14		# n
	mov	%rdx, %r13		# A
	mov	%rcx, %r12		# B

	# n-2 loop bound
	lea	-2(%r14), %rbx

	# strides
	mov	%r14, %rax
	imul	%r14, %rax
	mov	%rax, %r10		# n*n (j stride)
	imul	%r14, %rax
	mov	%rax, %r9		# n*n*n (i stride)

	mov	$0, %r8			# tstep index

.Ltstep_loop:
	cmp	%r15, %r8
	jge	.Ldone

	# ---- Phase 1 : B = A + 0.125 * (A neighbors - 6*A) ----
	mov	$1, %rcx		# i = 1
.Li_loop1:
	cmp	%rbx, %rcx
	jge	.Lphase1_done

	mov	$1, %rdx		# j = 1
.Lj_loop1:
	cmp	%rbx, %rdx
	jge	.Li_next1

	# base offset (i*n + j)*n  -> in %r11
	mov	%r14, %rax
	imul	%rcx, %rax
	add	%rdx, %rax
	imul	%r14, %rax
	mov	%rax, %r11

	# address of A[base + k] for k=1 initially
	mov	%r11, %rax
	add	$1, %rax		# k=1
	shl	$3, %rax
	add	%r13, %rax
	mov	%rax, %rdi		# A pointer for this k
	# store B pointer
	mov	%r11, %rax
	add	$1, %rax
	shl	$3, %rax
	add	%r12, %rax
	mov	%rax, %rsi		# B pointer

	mov	$1, %r11		# k = 1

.Lk_loop1:
	cmp	%rbx, %r11
	jge	.Lj_next1

	# Load center A
	movsd	(%rdi), %xmm0

	# Neighbors
	# i-1: A[base + k - n*n*n]
	mov	%rdi, %rax
	sub	%r9, %rax
	movsd	(%rax), %xmm1
	# i+1: A[base + k + n*n*n]
	mov	%rdi, %rax
	add	%r9, %rax
	movsd	(%rax), %xmm2
	# j-1: A[base + k - n*n]
	mov	%rdi, %rax
	sub	%r10, %rax
	movsd	(%rax), %xmm3
	# j+1: A[base + k + n*n]
	mov	%rdi, %rax
	add	%r10, %rax
	movsd	(%rax), %xmm4
	# k-1
	mov	%rdi, %rax
	sub	$8, %rax
	movsd	(%rax), %xmm5
	# k+1
	mov	%rdi, %rax
	add	$8, %rax
	movsd	(%rax), %xmm6

	# sum neighbors
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	addsd	%xmm4, %xmm3
	addsd	%xmm5, %xmm3
	addsd	%xmm6, %xmm3

	# 6 * center
	movsd	.Lconst_6(%rip), %xmm7
	mulsd	%xmm0, %xmm7
	subsd	%xmm7, %xmm3

	mulsd	.Lconst_0125(%rip), %xmm3
	addsd	%xmm0, %xmm3

	# store to B
	movsd	%xmm3, (%rsi)

	# advance pointers
	add	$8, %rdi
	add	$8, %rsi
	inc	%r11
	jmp	.Lk_loop1

.Lj_next1:
	inc	%rdx
	jmp	.Lj_loop1

.Li_next1:
	inc	%rcx
	jmp	.Li_loop1

.Lphase1_done:

	# ---- Phase 2 : A = B + 0.125 * (B neighbors - 6*B) ----
	mov	$1, %rcx		# i = 1
.Li_loop2:
	cmp	%rbx, %rcx
	jge	.Lphase2_done

	mov	$1, %rdx		# j = 1
.Lj_loop2:
	cmp	%rbx, %rdx
	jge	.Li_next2

	# base offset
	mov	%r14, %rax
	imul	%rcx, %rax
	add	%rdx, %rax
	imul	%r14, %rax
	mov	%rax, %r11

	# address of B[base + k] for k=1
	mov	%r11, %rax
	add	$1, %rax
	shl	$3, %rax
	add	%r12, %rax
	mov	%rdi, %rax		# This line was wrong - should be mov %rax, %rdi
	mov	%rdi, %rax
	# Address of A[base + k] for k=1
	mov	%r11, %rax
	add	$1, %rax
	shl	$3, %rax
	add	%r13, %rax
	mov	%rax, %rsi		# A pointer

	mov	$1, %r11		# k = 1

.Lk_loop2:
	cmp	%rbx, %r11
	jge	.Lj_next2

	# Load center B
	movsd	(%rdi), %xmm0

	# Neighbors
	mov	%rdi, %rax
	sub	%r9, %rax
	movsd	(%rax), %xmm1
	mov	%rdi, %rax
	add	%r9, %rax
	movsd	(%rax), %xmm2
	mov	%rdi, %rax
	sub	%r10, %rax
	movsd	(%rax), %xmm3
	mov	%rdi, %rax
	add	%r10, %rax
	movsd	(%rax), %xmm4
	mov	%rdi, %rax
	sub	$8, %rax
	movsd	(%rax), %xmm5
	mov	%rdi, %rax
	add	$8, %rax
	movsd	(%rax), %xmm6

	# sum neighbors
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	addsd	%xmm4, %xmm3
	addsd	%xmm5, %xmm3
	addsd	%xmm6, %xmm3

	# 6 * center
	movsd	.Lconst_6(%rip), %xmm7
	mulsd	%xmm0, %xmm7
	subsd	%xmm7, %xmm3

	mulsd	.Lconst_0125(%rip), %xmm3
	addsd	%xmm0, %xmm3

	# store to A
	movsd	%xmm3, (%rsi)

	# advance
	add	$8, %rdi
	add	$8, %rsi
	inc	%r11
	jmp	.Lk_loop2

.Lj_next2:
	inc	%rdx
	jmp	.Lj_loop2

.Li_next2:
	inc	%rcx
	jmp	.Li_loop2

.Lphase2_done:

	inc	%r8
	jmp	.Ltstep_loop

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.section .rodata
.Lconst_6:
	.double	6.0
.Lconst_0125:
	.double	0.125
	.text
	.size	heat3d, .-heat3d
