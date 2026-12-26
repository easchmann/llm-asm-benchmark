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

	# Calculate n-2, n*n, n*n*(n-2)
	mov	%r14, %rax
	sub	$2, %rax
	mov	%rax, %rbx		# n-2 (loop count for i,j,k)

	mov	%r14, %rax
	imul	%r14, %rax
	mov	%rax, %r11		# n*n

	# Precompute offsets for index calculations
	mov	%r11, %rax
	imul	%rbx, %rax
	mov	%rax, %r10		# n*n*(n-2)

	# Loop over tsteps
	mov	$0, %r9
.Ltstep_loop:
	cmp	%r15, %r9
	jge	.Ldone

	# --- Phase 1: A -> B ---
	call	.phase1

	# --- Phase 2: B -> A ---
	call	.phase2

	inc	%r9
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
	mov	$1, %r8		# j
.Lj_loop1:
	cmp	%rbx, %r8
	jge	.Li_next1

	# Calculate base offset for (i,j,k)
	# Base = (i*n + j)*n
	mov	%r14, %rax
	imul	%rcx, %rax
	add	%r8, %rax
	imul	%r14, %rax
	mov	%rax, %rbp		# base offset for this row

	# for k = 1 to n-2
	mov	$1, %rdi		# k
.Lk_loop1:
	cmp	%rbx, %rdi
	jge	.Lj_next1

	# Compute index = base + k
	mov	%rbp, %rax
	add	%rdi, %rax
	shl	$3, %rax		# *8 for double

	# Load A[i][j][k]
	mov	%r13, %rdx
	add	%rax, %rdx
	movsd	(%rdx), %xmm0

	# Load neighbors along x (i-1, i+1)
	mov	%rbp, %rax
	sub	%r11, %rax		# (i-1)*n*n + j*n + k
	add	%rdi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm1
	addsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm0		# 2*A[i][j][k]
	movsd	%xmm1, %xmm2
	mulsd	%xmm2, %xmm2		# not needed, just use registers

	# y neighbors (j-1, j+1)
	mov	%rbp, %rax
	sub	%r14, %rax		# j-1
	add	%rdi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm3
	mov	%rbp, %rax
	add	%r14, %rax		# j+1
	add	%rdi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm4

	# z neighbors (k-1, k+1)
	mov	%rbp, %rax
	add	%rdi, %rax
	sub	$1, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm5
	mov	%rbp, %rax
	add	%rdi, %rax
	add	$1, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm6

	# Now compute:
	# x1 + x2 + y1 + y2 + z1 + z2 - 6*A[i][j][k]
	# then multiply by 0.125 and add to A[i][j][k]

	addsd	%xmm1, %xmm3
	addsd	%xmm4, %xmm3
	addsd	%xmm5, %xmm3
	addsd	%xmm6, %xmm3		# x1+y1+y2+z1+z2

	# x1 is not included; need to add x2 actually
	# Wait: x1 is A[i-1], x2 is A[i+1]
	# Let's redo from scratch properly
	# We'll use xmm1 = A[i-1], xmm2 = A[i+1]
	mov	%rbp, %rax
	sub	%r11, %rax
	add	%rdi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm1		# A[i-1]
	mov	%rbp, %rax
	add	%r11, %rax
	add	%rdi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm2		# A[i+1]

	# y neighbors
	mov	%rbp, %rax
	sub	%r14, %rax
	add	%rdi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm3		# A[j-1]
	mov	%rbp, %rax
	add	%r14, %rax
	add	%rdi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm4		# A[j+1]

	# z neighbors
	mov	%rbp, %rax
	add	%rdi, %rax
	sub	$1, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm5		# A[k-1]
	mov	%rbp, %rax
	add	%rdi, %rax
	add	$1, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	(%rax), %xmm6		# A[k+1]

	# Sum neighbors
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	addsd	%xmm4, %xmm3
	addsd	%xmm5, %xmm3
	addsd	%xmm6, %xmm3		# sum of all 6 neighbors

	# subtract 6*A[i][j][k]
	movsd	%xmm0, %xmm7
	mulsd	$6.0, %xmm7
	subsd	%xmm7, %xmm3

	# multiply by 0.125
	mulsd	.Lconst_0125(%rip), %xmm3

	# add to A[i][j][k]
	addsd	%xmm0, %xmm3

	# store to B
	mov	%r12, %rdx
	add	%rax, %rdx		# but rax was used for z+1 calculation; need to recalc
	# Actually, we need to recompute the address for B (same index)
	mov	%rbp, %rax
	add	%rdi, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	%xmm3, (%rax)

	inc	%rdi
	jmp	.Lk_loop1

.Lj_next1:
	inc	%r8
	jmp	.Lj_loop1

.Li_next1:
	inc	%rcx
	jmp	.Li_loop1

.Lphase1_done:
	ret

# Phase 2: compute A from B (similar, but swap A and B)
.phase2:
	mov	$1, %rcx		# i
.Li_loop2:
	cmp	%rbx, %rcx
	jge	.Lphase2_done

	mov	$1, %r8		# j
.Lj_loop2:
	cmp	%rbx, %r8
	jge	.Li_next2

	mov	%r14, %rax
	imul	%rcx, %rax
	add	%r8, %rax
	imul	%r14, %rax
	mov	%rbp, %rbp		# base offset (reuse rbp)

	mov	$1, %rdi		# k
.Lk_loop2:
	cmp	%rbx, %rdi
	jge	.Lj_next2

	# Compute index = base + k
	mov	%rbp, %rax
	add	%rdi, %rax
	shl	$3, %rax

	# Load B[i][j][k]
	mov	%r12, %rdx
	add	%rax, %rdx
	movsd	(%rdx), %xmm0

	# Neighbors from B
	mov	%rbp, %rax
	sub	%r11, %rax
	add	%rdi, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	(%rax), %xmm1
	mov	%rbp, %rax
	add	%r11, %rax
	add	%rdi, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	(%rax), %xmm2

	mov	%rbp, %rax
	sub	%r14, %rax
	add	%rdi, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	(%rax), %xmm3
	mov	%rbp, %rax
	add	%r14, %rax
	add	%rdi, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	(%rax), %xmm4

	mov	%rbp, %rax
	add	%rdi, %rax
	sub	$1, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	(%rax), %xmm5
	mov	%rbp, %rax
	add	%rdi, %rax
	add	$1, %rax
	shl	$3, %rax
	add	%r12, %rax
	movsd	(%rax), %xmm6

	# Sum neighbors
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	addsd	%xmm4, %xmm3
	addsd	%xmm5, %xmm3
	addsd	%xmm6, %xmm3

	# subtract 6*B[i][j][k]
	movsd	%xmm0, %xmm7
	mulsd	$6.0, %xmm7
	subsd	%xmm7, %xmm3

	# multiply by 0.125
	mulsd	.Lconst_0125(%rip), %xmm3

	# add to B[i][j][k]
	addsd	%xmm0, %xmm3

	# store to A
	mov	%rbp, %rax
	add	%rdi, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	%xmm3, (%rax)

	inc	%rdi
	jmp	.Lk_loop2

.Lj_next2:
	inc	%r8
	jmp	.Lj_loop2

.Li_next2:
	inc	%rcx
	jmp	.Li_loop2

.Lphase2_done:
	ret

	.section .rodata
.Lconst_0125:
	.double	0.125
	.text
	.size	heat3d, .-heat3d
