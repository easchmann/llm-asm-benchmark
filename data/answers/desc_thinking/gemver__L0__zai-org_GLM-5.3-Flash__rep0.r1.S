# gemver - Polybench-style GEMVER kernel
# GNU assembler, AT&T syntax, x86-64 System V
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register mapping (System V):
#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   xmm0 = alpha, xmm1 = beta
# Stack layout (rbp-relative after prologue):
#   16(%rbp) = w
#   24(%rbp) = x
#   32(%rbp) = y
#   40(%rbp) = z

	.text
	.globl gemver
	.type gemver, @function
gemver:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Save scalar arguments
	mov	%rdi, %rbx		# rbx = n
	mov	%rsi, %r12		# r12 = A
	movsd	%xmm0, -8(%rsp)		# spill alpha
	movsd	%xmm1, -16(%rsp)	# spill beta

# ------------------------------------------------------------------
# Part 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#          (vectorized over j, exactly preserving per-element order)
# ------------------------------------------------------------------
	xor	%r13d, %r13d		# i = 0
.Lp1_i:
	cmp	%rbx, %r13
	jge	.Lp1_done

	# broadcast u1[i], u2[i]
	movsd	(%rdx,%r13,8), %xmm2	# u1[i]
	unpcklpd %xmm2, %xmm2
	movsd	(%r8,%r13,8), %xmm3	# u2[i]
	unpcklpd %xmm3, %xmm3

	# row pointer: A + i*n
	mov	%r13, %rax
	imul	%rbx, %rax
	lea	(%r12,%rax,8), %r14	# r14 = &A[i*n]

	mov	%rcx, %rdi		# rdi = v1 (moving)
	mov	%r9, %rsi		# rsi = v2 (moving)
	lea	(%r14,%rbx,8), %r15	# r15 = end of row

.Lp1_j:
	mov	%r15, %rax
	sub	%r14, %rax
	cmp	$16, %rax
	jl	.Lp1_tail

	movupd	(%r14), %xmm0		# A pair
	movupd	(%rdi), %xmm4		# v1 pair
	mulpd	%xmm2, %xmm4		# u1[i]*v1[j]
	movupd	(%rsi), %xmm5		# v2 pair
	mulpd	%xmm3, %xmm5		# u2[i]*v2[j]
	addpd	%xmm4, %xmm0
	addpd	%xmm5, %xmm0
	movupd	%xmm0, (%r14)

	add	$16, %r14
	add	$16, %rdi
	add	$16, %rsi
	jmp	.Lp1_j

.Lp1_tail:
	test	%rax, %rax
	je	.Lp1_next

	movsd	(%r14), %xmm0		# A[i][j]
	movsd	(%rdi), %xmm4
	mulsd	%xmm2, %xmm4
	movsd	(%rsi), %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm4, %xmm0
	addsd	%xmm5, %xmm0
	movsd	%xmm0, (%r14)

.Lp1_next:
	inc	%r13
	jmp	.Lp1_i
.Lp1_done:

# ------------------------------------------------------------------
# Part 2: x[i] += beta * A[j][i] * y[j]   for all j
# Loops interchanged (per-i accumulation order over j is unchanged):
#   for j: for i: x[i] += beta * A[j*n+i] * y[j]
# Vectorized over i (contiguous A row and x).
# ------------------------------------------------------------------
	mov	24(%rbp), %r13		# r13 = x
	mov	32(%rbp), %rcx		# rcx = y
	mov	%r12, %r14		# r14 = &A[j*n] (moving)

	movsd	-16(%rsp), %xmm6
	unpcklpd %xmm6, %xmm6		# beta broadcast

	xor	%r15d, %r15d		# j = 0
.Lp2_j:
	cmp	%rbx, %r15
	jge	.Lp2_done

	movsd	(%rcx), %xmm7
	unpcklpd %xmm7, %xmm7		# y[j] broadcast

	mov	%r14, %rdi		# rdi = A row (moving)
	mov	%r13, %rsi		# rsi = x (moving)
	lea	(%r14,%rbx,8), %r10	# r10 = end of row

.Lp2_i:
	mov	%r10, %rax
	sub	%rdi, %rax
	cmp	$16, %rax
	jl	.Lp2_tail

	movupd	(%rdi), %xmm0		# A[j*n+i] pair
	mulpd	%xmm6, %xmm0		# * beta
	mulpd	%xmm7, %xmm0		# * y[j]
	movupd	(%rsi), %xmm4		# x pair
	addpd	%xmm0, %xmm4
	movupd	%xmm4, (%rsi)

	add	$16, %rdi
	add	$16, %rsi
	jmp	.Lp2_i

.Lp2_tail:
	test	%rax, %rax
	je	.Lp2_next

	movsd	(%rdi), %xmm0
	mulsd	%xmm6, %xmm0
	mulsd	%xmm7, %xmm0
	movsd	(%rsi), %xmm4
	addsd	%xmm0, %xmm4
	movsd	%xmm4, (%rsi)

.Lp2_next:
	inc	%r15
	add	$8, %rcx
	lea	(%r14,%rbx,8), %r14
	jmp	.Lp2_j
.Lp2_done:

# ------------------------------------------------------------------
# Part 3: x[i] += z[i]   (vectorized over pairs)
# ------------------------------------------------------------------
	mov	24(%rbp), %r13		# x
	mov	40(%rbp), %r14		# z
	mov	%rbx, %r15
	shl	$3, %r15		# total bytes
.Lp3_loop:
	cmp	$16, %r15
	jl	.Lp3_tail

	movupd	(%r13), %xmm0
	movupd	(%r14), %xmm4
	addpd	%xmm4, %xmm0
	movupd	%xmm0, (%r13)
	add	$16, %r13
	add	$16, %r14
	sub	$16, %r15
	jmp	.Lp3_loop

.Lp3_tail:
	test	%r15, %r15
	je	.Lp3_done
	movsd	(%r13), %xmm0
	addsd	(%r14), %xmm0
	movsd	%xmm0, (%r13)
.Lp3_done:

# ------------------------------------------------------------------
# Part 4: w[i] += alpha * A[i][j] * x[j]   for all j (scalar, exact order)
# ------------------------------------------------------------------
	mov	16(%rbp), %r14		# r14 = w (moving)
	mov	24(%rbp), %r13		# r13 = x

	movsd	-8(%rsp), %xmm6
	unpcklpd %xmm6, %xmm6		# alpha broadcast (low lane used too)

	xor	%r15d, %r15d		# i = 0
.Lp4_i:
	cmp	%rbx, %r15
	jge	.Lp4_done

	mov	%r15, %rax
	imul	%rbx, %rax
	lea	(%r12,%rax,8), %rsi	# rsi = &A[i*n]
	mov	%r13, %rdi		# rdi = x (moving)
	lea	(%rsi,%rbx,8), %r10	# r10 = end of row
	movsd	(%r14), %xmm1		# accumulator = w[i]

.Lp4_j:
	cmp	%rsi, %r10
	je	.Lp4_next
	movsd	(%rsi), %xmm0		# A[i][j]
	mulsd	%xmm6, %xmm0		# * alpha
	mulsd	(%rdi), %xmm0		# * x[j]
	addsd	%xmm0, %xmm1
	add	$8, %rsi
	add	$8, %rdi
	jmp	.Lp4_j

.Lp4_next:
	movsd	%xmm1, (%r14)
	add	$8, %r14
	inc	%r15
	jmp	.Lp4_i
.Lp4_done:

	# Epilogue
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size gemver, .-gemver
