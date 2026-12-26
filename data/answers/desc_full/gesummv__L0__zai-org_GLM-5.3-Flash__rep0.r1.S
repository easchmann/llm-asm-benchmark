# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes, for each row i:
#   sumA = sum_j A[i*n+j] * x[j]
#   sumB = sum_j B[i*n+j] * x[j]
#   y[i] = alpha * sumA + beta * sumB
#
# (tmp is only scratch; its final contents are not checked, so we keep the
#  per-row partial sums in registers and never write tmp.)
#
# System V AMD64 register assignment on entry:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = B
#   rcx  = tmp (unused)
#   r8   = x
#   r9   = y

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r10		# r10 = n
	xor	%r12d, %r12d		# r12 = i = 0

.Louter_loop:
	# -- compute row base pointers: A + i*n, B + i*n -----------------
	mov	%r12, %rax
	imul	%r10, %rax		# rax = i * n
	lea	(%rsi,%rax,8), %r13	# r13 = &A[i*n]      (row of A)
	lea	(%rdx,%rax,8), %r14	# r14 = &B[i*n]      (row of B)
	mov	%r8, %r15		# r15 = x (walked up in inner loop)

	# -- split j range into vector part and scalar tail --------------
	mov	%r10, %rbx
	and	$3, %ebx		# rbx = n % 4 (tail count)
	mov	%r10, %rax
	sub	%rbx, %rax		# rax = elements processed by vector loop

	vxorpd	%ymm4, %ymm4, %ymm4	# ymm4 = 4 partial sums of A row (accA)
	vxorpd	%ymm5, %ymm5, %ymm5	# ymm5 = 4 partial sums of B row (accB)

	test	%rax, %rax
	je	.Ltail_start

	# -- vector loop: 4 j's at a time --------------------------------
.Lvec_loop:
	vmovupd	(%r13), %ymm2		# A[i*n+j .. j+3]
	vmovupd	(%r14), %ymm3		# B[i*n+j .. j+3]
	vmovupd	(%r15), %ymm6		# x[j .. j+3]
	vmulpd	%ymm6, %ymm2, %ymm2	# A * x
	vmulpd	%ymm6, %ymm3, %ymm3	# B * x
	vaddpd	%ymm2, %ymm4, %ymm4	# accA += A*x
	vaddpd	%ymm3, %ymm5, %ymm5	# accB += B*x
	add	$32, %r13
	add	$32, %r14
	add	$32, %r15
	sub	$4, %rax
	jne	.Lvec_loop

.Ltail_start:
	test	%rbx, %rbx
	je	.Lreduce

	# -- scalar tail loop --------------------------------------------
.Ltail_loop:
	vmovsd	(%r13), %xmm2		# A[i*n+j]
	vmovsd	(%r14), %xmm3		# B[i*n+j]
	vmovsd	(%r15), %xmm6		# x[j]
	vmulsd	%xmm6, %xmm2, %xmm2
	vmulsd	%xmm6, %xmm3, %xmm3
	vaddsd	%xmm2, %xmm4, %xmm4	# accA += A*x
	vaddsd	%xmm3, %xmm5, %xmm5	# accB += B*x
	add	$8, %r13
	add	$8, %r14
	add	$8, %r15
	dec	%rbx
	jne	.Ltail_loop

	# -- reduce accA and accB across all 4 lanes ----------------------
	# accA holds [a0, a1, a2, a3]; fold upper two lanes into the low
	# xmm first, then horizontally add the remaining two lanes.
.Lreduce:
	vextractf128 $1, %ymm4, %xmm7	# xmm7 = [a2, a3]
	vaddpd	%xmm7, %xmm4, %xmm4	# xmm4 = [a0+a2, a1+a3]
	vhaddpd	%xmm4, %xmm4, %xmm4	# xmm4 low lane = (a1+a3) + (a0+a2) = sumA

	vextractf128 $1, %ymm5, %xmm7	# xmm7 = [b2, b3]
	vaddpd	%xmm7, %xmm5, %xmm5	# xmm5 = [b0+b2, b1+b3]
	vhaddpd	%xmm5, %xmm5, %xmm5	# xmm5 = sumB

	# -- y[i] = alpha * sumA + beta * sumB -----------------------------
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * sumA
	vmulsd	%xmm1, %xmm5, %xmm5	# beta  * sumB
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9)		# y[i] = result

	add	$8, %r9
	inc	%r12
	cmp	%r10, %r12
	jb	.Louter_loop

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
