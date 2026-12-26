	.text
	.globl	gesummv
	.type	gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta
# rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y
gesummv:
	movq	%rsi, %r10		# r10 = pointer to current row of A
	movq	%rdx, %r11		# r11 = pointer to current row of B
	movq	%rdi, %rsi
	shlq	$3, %rsi		# rsi = 8*n (row stride, scalar loop bound)
	movq	%rdi, %rdx
	shrq	$2, %rdx
	shlq	$5, %rdx		# rdx = 8*(n & ~3) (vector loop bound)
	vbroadcastsd	%xmm0, %ymm4	# alpha broadcast to all lanes
	vbroadcastsd	%xmm1, %ymm5	# beta broadcast to all lanes
	xorl	%ecx, %ecx		# i = 0

.Lrow_loop:
	vxorpd	%ymm6, %ymm6, %ymm6	# accumulator for A-row dot product
	vxorpd	%ymm7, %ymm7, %ymm7	# accumulator for B-row dot product
	xorl	%eax, %eax		# byte offset = 8*j

	# 4-wide vector loop over columns
	cmpq	%rdx, %rax
	jae	.Lreduce
.Lvec_loop:
	vmovupd	(%r8,%rax), %ymm10	# x[j..j+3]
	vmovupd	(%r10,%rax), %ymm8	# A[i][j..j+3]
	vmulpd	%ymm10, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm6, %ymm6
	vmovupd	(%r11,%rax), %ymm9	# B[i][j..j+3]
	vmulpd	%ymm10, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm7, %ymm7
	addq	$32, %rax
	cmpq	%rdx, %rax
	jb	.Lvec_loop

.Lreduce:
	# horizontal sum of ymm6 -> low lane of xmm6
	vextractf128	$1, %ymm6, %xmm12
	vaddpd	%xmm12, %xmm6, %xmm6
	vunpckhpd	%xmm6, %xmm6, %xmm12
	vaddsd	%xmm12, %xmm6, %xmm6
	# horizontal sum of ymm7 -> low lane of xmm7
	vextractf128	$1, %ymm7, %xmm13
	vaddpd	%xmm13, %xmm7, %xmm7
	vunpckhpd	%xmm7, %xmm7, %xmm13
	vaddsd	%xmm13, %xmm7, %xmm7

	# scalar remainder loop (0..3 iterations)
	cmpq	%rsi, %rax
	jae	.Lcombine
.Lscalar_loop:
	vmovsd	(%r8,%rax), %xmm10	# x[j]
	vmovsd	(%r10,%rax), %xmm8	# A[i][j]
	vmulsd	%xmm10, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6
	vmovsd	(%r11,%rax), %xmm9	# B[i][j]
	vmulsd	%xmm10, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm7, %xmm7
	addq	$8, %rax
	cmpq	%rsi, %rax
	jb	.Lscalar_loop

.Lcombine:
	vmulsd	%xmm4, %xmm6, %xmm6	# alpha * sA
	vmulsd	%xmm5, %xmm7, %xmm7	# beta * sB
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, (%r9,%rcx,8)	# y[i] = alpha*sA + beta*sB

	addq	%rsi, %r10		# advance to next row of A
	addq	%rsi, %r11		# advance to next row of B
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv
