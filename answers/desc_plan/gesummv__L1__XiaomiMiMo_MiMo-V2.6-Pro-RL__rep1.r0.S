# gesummv.s — x86-64 System V, GNU as, AT&T syntax
#
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y);
#
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Row-major n x n matrices A and B; tmp, x, y have n elements.
# For each row i:
#     tmp[i] = sum_j A[i][j]*x[j]
#     y[i]   = alpha*tmp[i] + beta*(sum_j B[i][j]*x[j])
#
# Both dot products of a row are computed together in AVX registers
# (4 partial sums each), reduced once per row, and only then stored:
# y is output-only, so it is never read from memory.

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx
	movq	%rdi, %rbx		# row counter = n (rdi keeps original n)
	leaq	(,%rdi,8), %r10		# row stride in bytes = 8*n
	movq	%rdi, %r11
	andq	$-4, %r11		# vecLimit = n & ~3 (elements per AVX loop)

.Lrow:
	vxorpd	%ymm5, %ymm5, %ymm5	# accA = 0
	vxorpd	%ymm6, %ymm6, %ymm6	# accB = 0
	xorl	%eax, %eax		# j = 0 (element index)
	testq	%r11, %r11
	je	.Lreduce

	.p2align 4
.Lvec:					# AVX kernel: 4 doubles per iteration
	vmovupd	(%rsi,%rax,8), %ymm2	# A[i][j..j+3]
	vmovupd	(%rdx,%rax,8), %ymm3	# B[i][j..j+3]
	vmovupd	(%r8,%rax,8),  %ymm4	# x[j..j+3]
	vmulpd	%ymm4, %ymm2, %ymm2	# A*x
	vmulpd	%ymm4, %ymm3, %ymm3	# B*x
	vaddpd	%ymm5, %ymm2, %ymm5	# accA += A*x
	vaddpd	%ymm6, %ymm3, %ymm6	# accB += B*x
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lvec

.Lreduce:				# horizontal reduction -> low lanes
	vextractf128 $1, %ymm5, %xmm2
	vaddpd	%xmm2, %xmm5, %xmm5
	vhaddpd	%xmm5, %xmm5, %xmm5	# xmm5[0] = sumA
	vextractf128 $1, %ymm6, %xmm3
	vaddpd	%xmm3, %xmm6, %xmm6
	vhaddpd	%xmm6, %xmm6, %xmm6	# xmm6[0] = sumB

	cmpq	%rdi, %rax
	jae	.Lstore

	.p2align 4
.Ltail:					# scalar tail: n mod 4 elements, in order
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	(%r8,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm5, %xmm5
	vmovsd	(%rdx,%rax,8), %xmm2
	vmulsd	(%r8,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ltail

.Lstore:
	vmovsd	%xmm5, (%rcx)		# tmp[i] = sumA
	vmulsd	%xmm5, %xmm0, %xmm2	# alpha * sumA
	vmulsd	%xmm6, %xmm1, %xmm6	# beta  * sumB
	vaddsd	%xmm6, %xmm2, %xmm2	# alpha*tmp[i] + beta*sumB
	vmovsd	%xmm2, (%r9)		# y[i] = ...
	addq	$8, %rcx		# tmp++
	addq	$8, %r9			# y++
	addq	%r10, %rsi		# A += 8*n  (next row)
	addq	%r10, %rdx		# B += 8*n  (next row)
	decq	%rbx
	jnz	.Lrow

	vzeroupper
	popq	%rbx
	ret
	.size	gesummv, .-gesummv
