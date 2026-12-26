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

	# n-2 for loop bounds
	mov	%r14, %rax
	sub	$2, %rax
	mov	%rax, %rbx		# n-2

	# n*n
	mov	%r14, %rax
	imul	%r14, %rax
	mov	%r11, %rax		# n*n  (use rax temporarily)
	mov	%rax, %r10		# save n*n in r10

	# Precompute n*n*(n-2) for i-stride in address calculations
	mov	%r10, %rax
	imul	%rbx, %rax
	mov	%rax, %r9		# n*n*(n-2)

	# Loop over tsteps
	mov	$0, %r8
.Ltstep_loop:
	cmp	%r15, %r8
	jge	.Ldone

	# Phase 1: B = A + 0.125 * (A[i±1,j,k] + A[i,j±1,k] + A[i,j,k±1] - 6*A[i,j,k])
	call	.phase1

	# Phase 2: A = B + 0.125 * (B[i±1,j,k] + B[i,j±1,k] + B[i,j,k±1] - 6*B[i,j,k])
	call	.phase2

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

# Phase 1: compute B from A
.phase1:
	# for i = 1 to n-2
	mov	$1, %rcx		# i
.Li_loop1:
	cmp	%rbx, %rcx
	jge	.Lphase1_done

	# for j = 1 to n-2
	mov	$1, %rdx		# j
.Lj_loop1:
	cmp	%rbx, %rdx
	jge	.Li_next1

	# base = (i*n + j)*n  (offset in doubles)
	mov	%r14, %rax
	imul	%rcx, %rax
	add	%rdx, %rax
	imul	%r14, %rax
	mov	%rbp, %rax		# base offset (in doubles)

	# for k = 1 to n-2
	mov	$1, %rsi		# k
.Lk_loop1:
	cmp	%rbx, %rsi
	jge	.Lj_next1

	# index = base + k
	mov	%rbp, %rax
	add	%rsi, %rax
	shl	$3, %rax		# *8 bytes

	# Load A[i][j][k]
	mov	%r13, %rdi
	add	%rax, %rdi
	movsd	(%rdi), %xmm0		# A_center

	# Neighbor i-1
	mov	%rbp, %rax
	sub	%r10, %rax		# n*n
	add	%rsi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm1		# A[i-1]

	# Neighbor i+1
	mov	%rbp, %rax
	add	%r10, %rax
	add	%rsi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm2		# A[i+1]

	# Neighbor j-1
	mov	%rbp, %rax
	sub	%r14, %rax
	add	%rsi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm3		# A[j-1]

	# Neighbor j+1
	mov	%rbp, %rax
	add	%r14, %rax
	add	%rsi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm4		# A[j+1]

	# Neighbor k-1
	mov	%rbp, %rax
	add	%rsi, %rax
	sub	$1, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm5		# A[k-1]

	# Neighbor k+1
	mov	%rbp, %rax
	add	%rsi, %rax
	add	$1, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm6		# A[k+1]

	# Sum neighbors
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	addsd	%xmm4, %xmm3
	addsd	%xmm5, %xmm3
	addsd	%xmm6, %xmm3		# sum = xmm3

	# subtract 6 * A_center
	movsd	%xmm0, %xmm7
	mulsd	.Lconst_6(%rip), %xmm7
	subsd	%xmm7, %xmm3

	# multiply by 0.125
	mulsd	.Lconst_0125(%rip), %xmm3

	# add A_center
	addsd	%xmm0, %xmm3

	# store to B
	mov	%rbp, %rax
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
	ret

# Phase 2: compute A from B (same as Phase 1 but swap A and B)
.phase2:
	mov	$1, %rcx		# i
.Li_loop2:
	cmp	%rbx, %rcx
	jge	.Lphase2_done

	mov	$1, %rdx		# j
.Lj_loop2:
	cmp	%rbx, %rdx
	jge	.Li_next2

	mov	%r14, %rax
	imul	%rcx, %rax
	add	%rdx, %rax
	imul	%r14, %rax
	mov	%rbp, %rax		# base

	mov	$1, %rsi		# k
.Lk_loop2:
	cmp	%rbx, %rsi
	jge	.Lj_next2

	mov	%rbp, %rax
	add	%rsi, %rax
	shl	$3, %rax

	# Load B[i][j][k]
	mov	%r12, %rdi
	add	%rax, %rdi
	movsd	(%rdi), %xmm0

	# Neighbors from B
	mov	%rbp, %rax
	sub	%r10, %rax
	add	%rsi, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	(%rax), %xmm1

	mov	%rbp, %rax
	add	%r10, %rax
	add	%rsi, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	(%rax), %xmm2

	mov	%rbp, %rax
	sub	%r14, %rax
	add	%rsi, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	(%rax), %xmm3

	mov	%rbp, %rax
	add	%r14, %rax
	add	%rsi, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	(%rax), %xmm4

	mov	%rbp, %rax
	add	%rsi, %rax
	sub	$1, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	(%rax), %xmm5

	mov	%rbp, %rax
	add	%rsi, %rax
	add	$1, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	(%rax), %xmm6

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

	mov	%rbp, %rax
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
	ret

	.section .rodata
.Lconst_6:
	.double	6.0
.Lconst_0125:
	.double	0.125
	.text
	.size	heat3d, .-heat3d
