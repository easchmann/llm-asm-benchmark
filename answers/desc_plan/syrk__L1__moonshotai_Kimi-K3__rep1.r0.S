	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# Arguments (System V AMD64):
#   rdi = n, rsi = m, rdx = C, rcx = A
#   xmm0 = alpha, xmm1 = beta
#
# Register map after setup:
#   r9  = 8*m (A row stride, bytes)
#   r10 = 8*n (C row stride, bytes)
#   rbx = m - 16   (16-wide loop limit, signed)
#   r8  = m - 4    (4-wide loop limit, signed)
#   ymm4 = alpha x4, ymm5 = beta x4
#   r12 = i, r13 = j, rax = k
#   r14 = &A[i][0], r11 = &A[j][0], r15 = &C[i][0]
#   ymm0..ymm3 = dot-product accumulators
#   ymm6..ymm8 = temporaries

syrk:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	0(,%rsi,8), %r9		# r9  = 8*m
	leaq	0(,%rdi,8), %r10	# r10 = 8*n
	leaq	-16(%rsi), %rbx		# rbx = m - 16
	leaq	-4(%rsi), %r8		# r8  = m - 4

	# Broadcast scalars BEFORE anything overwrites xmm0/xmm1.
	vbroadcastsd	%xmm0, %ymm4	# ymm4 = alpha in all 4 lanes
	vbroadcastsd	%xmm1, %ymm5	# ymm5 = beta  in all 4 lanes

	movq	%rcx, %r14		# r14 = &A[0][0]
	movq	%rdx, %r15		# r15 = &C[0][0]
	xorq	%r12, %r12		# i = 0

.Louter:
	cmpq	%rdi, %r12
	jge	.Ldone			# while (i < n)

	movq	%rcx, %r11		# r11 = &A[0][0]
	xorq	%r13, %r13		# j = 0

.Linner:
	cmpq	%r12, %r13
	jg	.Linner_done		# while (j <= i) -- lower triangle incl. diagonal

	# ---- dot product s = sum_k A[i][k] * A[j][k] ----
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorq	%rax, %rax		# k = 0

	# 16-wide main phase (4 independent accumulators for ILP)
.Lvec16:
	cmpq	%rbx, %rax
	jg	.Lvec16_done		# while (k <= m-16)
	vmovupd	0(%r14,%rax,8), %ymm6
	vmovupd	0(%r11,%rax,8), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmovupd	32(%r14,%rax,8), %ymm6
	vmovupd	32(%r11,%rax,8), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmovupd	64(%r14,%rax,8), %ymm6
	vmovupd	64(%r11,%rax,8), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	96(%r14,%rax,8), %ymm6
	vmovupd	96(%r11,%rax,8), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	addq	$16, %rax
	jmp	.Lvec16
.Lvec16_done:

	# 4-wide phase
.Lvec4:
	cmpq	%r8, %rax
	jg	.Lvec4_done		# while (k <= m-4)
	vmovupd	(%r14,%rax,8), %ymm6
	vmovupd	(%r11,%rax,8), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Lvec4
.Lvec4_done:

	# Reduce 16 lanes -> scalar in xmm0 (low lane)
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm6
	vaddpd	%xmm6, %xmm0, %xmm0	# fold 256 -> 128
	vunpckhpd	%xmm0, %xmm0, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0	# fold 128 -> scalar

	# Scalar tail (k < m)
.Ltail:
	cmpq	%rsi, %rax
	jge	.Ltail_done
	vmovsd	(%r14,%rax,8), %xmm6
	vmovsd	(%r11,%rax,8), %xmm7
	vmulsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	incq	%rax
	jmp	.Ltail
.Ltail_done:

	# ---- C[i][j] = beta*C[i][j] + alpha*s ----
	vmulsd	%xmm4, %xmm0, %xmm0	# alpha * s
	vmovsd	(%r15,%r13,8), %xmm6
	vmulsd	%xmm5, %xmm6, %xmm6	# beta * C[i][j]
	vaddsd	%xmm6, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%r13,8)	# single scalar store: upper triangle untouched

	incq	%r13
	addq	%r9, %r11		# &A[j][0] += 8*m
	jmp	.Linner
.Linner_done:

	incq	%r12
	addq	%r9, %r14		# &A[i][0] += 8*m
	addq	%r10, %r15		# &C[i][0] += 8*n
	jmp	.Louter
.Ldone:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	syrk, .-syrk
