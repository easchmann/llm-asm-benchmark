	.text
	.globl	gesummv
	.type	gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
#   rdi = n
#   xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Computes: y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]

gesummv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	testq	%rdi, %rdi
	jle	.Ldone			# nothing to do if n <= 0

	xorq	%rbx, %rbx		# i = 0

.Lrow:
	# row pointers: &A[i][0], &B[i][0]
	movq	%rbx, %rax
	imulq	%rdi, %rax		# rax = i*n
	leaq	(%rsi,%rax,8), %r12	# r12 = A + i*n
	leaq	(%rdx,%rax,8), %r13	# r13 = B + i*n

	vxorpd	%ymm4, %ymm4, %ymm4	# accumulator for A row * x
	vxorpd	%ymm5, %ymm5, %ymm5	# accumulator for B row * x

	movq	%rdi, %r10
	andq	$-4, %r10		# r10 = n rounded down to multiple of 4

	xorq	%r14, %r14		# j = 0
	jmp	.Lvec_check
.Lvec_loop:
	vmovupd	(%r8,%r14,8), %ymm8	# xmm... ymm8 = x[j..j+3]
	vmovupd	(%r12,%r14,8), %ymm6	# A[i][j..j+3]
	vmulpd	%ymm8, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	(%r13,%r14,8), %ymm7	# B[i][j..j+3]
	vmulpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm5, %ymm5
	addq	$4, %r14
.Lvec_check:
	cmpq	%r10, %r14
	jb	.Lvec_loop

	# horizontal sum of ymm4 -> low lane of xmm4
	vextractf128	$1, %ymm4, %xmm6
	vaddpd	%xmm6, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4

	# horizontal sum of ymm5 -> low lane of xmm5
	vextractf128	$1, %ymm5, %xmm7
	vaddpd	%xmm7, %xmm5, %xmm5
	vunpckhpd	%xmm5, %xmm5, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5

	# scalar tail for remaining (n % 4) elements
	jmp	.Lrem_check
.Lrem_loop:
	vmovsd	(%r12,%r14,8), %xmm6
	vmulsd	(%r8,%r14,8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	(%r13,%r14,8), %xmm7
	vmulsd	(%r8,%r14,8), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5
	incq	%r14
.Lrem_check:
	cmpq	%rdi, %r14
	jb	.Lrem_loop

	# tmp[i] = sumA (scratch use)
	vmovsd	%xmm4, (%rcx,%rbx,8)

	# y[i] = alpha*sumA + beta*sumB
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * (A row . x)
	vmulsd	%xmm1, %xmm5, %xmm5	# beta  * (B row . x)
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%rbx,8)

	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lrow

.Ldone:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
