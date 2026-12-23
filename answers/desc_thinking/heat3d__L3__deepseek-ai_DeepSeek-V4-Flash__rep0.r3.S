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
	sub	$8, %rsp

	mov	%rdi, %r15		# tsteps
	mov	%rsi, %r14		# n
	mov	%rdx, %r13		# A
	mov	%rcx, %r12		# B

	# n-2 loop bound in rbx
	lea	-2(%r14), %rbx

	# n*n in r10
	mov	%r14, %rax
	imul	%r14, %rax
	mov	%rax, %r10

	# n*n*n in r9 (used for stride i dimension)
	imul	%r14, %rax
	mov	%rax, %r9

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
	mov	%rcx, %rax
	imul	%r14, %rax
	add	%rdx, %rax
	imul	%r14, %rax
	mov	%rax, %r11

	mov	$1, %rsi		# k = 1
.Lk_loop1:
	cmp	%rbx, %rsi
	jge	.Lj_next1

	# compute address A[base + k]
	mov	%r11, %rax
	add	%rsi, %rax
	shl	$3, %rax
	add	%r13, %rax

	movsd	(%rax), %xmm0		# A center in xmm0

	# neighbors: i-1, i+1, j-1, j+1, k-1, k+1
	# i-1
	sub	%r9, %rax
	movsd	(%rax), %xmm1		# A[i-1]
	# i+1
	add	$2, %r9
	add	%r9, %rax
	movsd	(%rax), %xmm2		# A[i+1]
	sub	%r9, %rax
	sub	$2, %r9

	# j-1
	sub	%r10, %rax
	movsd	(%rax), %xmm3		# A[j-1]
	# j+1
	add	$2, %r10
	add	%r10, %rax
	movsd	(%rax), %xmm4		# A[j+1]
	sub	%r10, %rax
	sub	$2, %r10

	# k-1
	dec	%rax
	movsd	(%rax), %xmm5		# A[k-1]
	# k+1
	add	$2, %rax
	movsd	(%rax), %xmm6		# A[k+1]
	dec	%rax

	# sum neighbors in xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	addsd	%xmm4, %xmm3
	addsd	%xmm5, %xmm3
	addsd	%xmm6, %xmm3

	# xmm7 = 6 * A_center
	movsd	%xmm0, %xmm7
	mulsd	.Lconst_6(%rip), %xmm7
	subsd	%xmm7, %xmm3

	mulsd	.Lconst_0125(%rip), %xmm3
	addsd	%xmm0, %xmm3

	# store to B[base + k]
	mov	%r11, %rax
	add	%rsi, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	%xmm3, (%rax)

	inc	%rsi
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

	mov	%rcx, %rax
	imul	%r14, %rax
	add	%rdx, %rax
	imul	%r14, %rax
	mov	%rax, %r11

	mov	$1, %rsi		# k = 1
.Lk_loop2:
	cmp	%rbx, %rsi
	jge	.Lj_next2

	# address B[base + k]
	mov	%r11, %rax
	add	%rsi, %rax
	shl	$3, %rax
	add	%r12, %rax

	movsd	(%rax), %xmm0		# B center

	sub	%r9, %rax
	movsd	(%rax), %xmm1
	add	$2, %r9
	add	%r9, %rax
	movsd	(%rax), %xmm2
	sub	%r9, %rax
	sub	$2, %r9

	sub	%r10, %rax
	movsd	(%rax), %xmm3
	add	$2, %r10
	add	%r10, %rax
	movsd	(%rax), %xmm4
	sub	%r10, %rax
	sub	$2, %r10

	dec	%rax
	movsd	(%rax), %xmm5
	add	$2, %rax
	movsd	(%rax), %xmm6
	dec	%rax

	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	addsd	%xmm4, %xmm3
	addsd	%xmm5, %xmm3
	addsd	%xmm6, %xmm3

	movsd	%xmm0, %xmm7
	mulsd	.Lconst_6(%rip), %xmm7
	subsd	%xmm7, %xmm3

	mulsd	.Lconst_0125(%rip), %xmm3
	addsd	%xmm0, %xmm3

	# store to A[base + k]
	mov	%r11, %rax
	add	%rsi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	%xmm3, (%rax)

	inc	%rsi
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
	add	$8, %rsp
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
